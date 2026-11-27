import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../core/constants.dart';
import '../core/customer_code.dart';
import '../core/result.dart';
import '../models/app_user.dart';

/// Auth + user-profile access, behind an interface so nothing above this
/// file ever imports `firebase_auth`/`cloud_firestore` directly — see
/// "Repository interfaces, not direct Firebase calls in UI" in
/// architecture_conventions.md.
abstract interface class AuthRepository {
  /// The signed-in user's full profile (from Firestore), or `null` when
  /// signed out. Combines Firebase Auth's state with a live listen on
  /// that user's doc, so a role change in the console is reflected
  /// without the user having to sign in again — this is what makes the
  /// Phase 1 "flip role in console → restart → land on owner shell" DoD
  /// work.
  Stream<AppUser?> authStateChanges();

  Future<Result<AppUser>> signIn({
    required String email,
    required String password,
  });

  /// Creates a customer account. There is no in-app owner registration —
  /// the single owner account is provisioned by hand in the Firebase
  /// console (see `project_decisions.md`), so every self-service sign-up
  /// is a customer.
  Future<Result<AppUser>> signUp({
    required String name,
    required String email,
    required String password,
    required bool marketingOptIn,
  });

  /// Emails a password-reset link (Firebase hosts the "new password"
  /// page). Succeeds even if no account uses [email], so the app never
  /// reveals which emails are registered.
  Future<Result<void>> sendPasswordResetEmail({required String email});

  /// Re-sends the "verify your email" link to the signed-in user.
  Future<Result<void>> resendVerificationEmail();

  /// Asks Firebase whether the email link has been clicked. If it has,
  /// [authStateChanges] emits the user again with `emailVerified: true`.
  Future<void> refreshEmailVerified();

  /// "Continue with Google" — works for sign-in and sign-up alike. A
  /// first-time Google user gets a new customer profile (marketing off).
  /// If the user closes the Google window, fails with code `cancelled`,
  /// which screens should simply ignore.
  Future<Result<AppUser>> signInWithGoogle();

  /// The signed-in customer's permanent code, creating one first for
  /// profiles made before codes existed.
  Future<Result<String>> ensureCustomerCode();

  /// Turns marketing emails/offers on or off for the signed-in user
  /// (UK GDPR: they can change their mind at any time).
  Future<Result<void>> updateMarketingOptIn(bool optIn);

  Future<void> signOut();
}

/// Runs the platform's Google sign-in and signs in to Firebase with it.
/// Returns null if the user cancelled. Swappable so tests can fake it.
typedef GoogleSignInFlow = Future<UserCredential?> Function(FirebaseAuth auth);

/// The real flow: a Firebase popup on web; on Android/iOS, the system's
/// Google account picker (google_sign_in), then Firebase.
Future<UserCredential?> defaultGoogleSignInFlow(FirebaseAuth auth) async {
  if (kIsWeb) {
    try {
      return await auth.signInWithPopup(GoogleAuthProvider());
    } on FirebaseAuthException catch (e) {
      const cancelCodes = {'popup-closed-by-user', 'cancelled-popup-request'};
      if (cancelCodes.contains(e.code)) return null;
      rethrow;
    }
  }

  final credential = await googleCredentialFromDevice();
  return credential == null ? null : auth.signInWithCredential(credential);
}

/// On Android/iOS: the system's Google account picker, as a Firebase
/// credential. Null if the user cancelled. Shared by sign-in and by
/// re-confirming before "Delete my account".
Future<AuthCredential?> googleCredentialFromDevice() async {
  final google = GoogleSignIn.instance;
  await (_googleInit ??= google.initialize());
  try {
    final account = await google.authenticate();
    return GoogleAuthProvider.credential(
      idToken: account.authentication.idToken,
    );
  } on GoogleSignInException catch (e) {
    if (e.code == GoogleSignInExceptionCode.canceled) return null;
    rethrow;
  }
}

/// google_sign_in must be initialised exactly once per app run.
Future<void>? _googleInit;

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    GoogleSignInFlow googleSignInFlow = defaultGoogleSignInFlow,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance,
       _googleSignInFlow = googleSignInFlow;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final GoogleSignInFlow _googleSignInFlow;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _firestore.collection(FirestoreCollections.users).doc(uid);

  DocumentReference<Map<String, dynamic>> _codeDoc(String code) =>
      _firestore.collection(FirestoreCollections.customerCodes).doc(code);

  @override
  Stream<AppUser?> authStateChanges() {
    // Combines two live streams: the Auth user and their Firestore
    // profile. When the Auth user changes, the old profile listener is
    // cancelled and a new one started (a "switch"). `userChanges` rather
    // than `authStateChanges` so a reload after the email link is clicked
    // is picked up too.
    late final StreamController<AppUser?> controller;
    StreamSubscription<User?>? authSub;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? profileSub;
    String? listeningToUid;
    Map<String, dynamic>? lastProfile;
    User? currentUser;

    void emit() {
      final user = currentUser;
      final data = lastProfile;
      controller.add(
        user == null || data == null
            ? null
            : AppUser.fromMap(
                user.uid,
                data,
                emailVerified: user.emailVerified,
              ),
      );
    }

    controller = StreamController<AppUser?>(
      onListen: () {
        authSub = _auth.userChanges().listen((user) {
          currentUser = user;
          // `user != null` matters: when signed out at app start, both
          // sides are null, and treating that as "same account" meant
          // "signed out" was never emitted (the splash screen hung).
          if (user != null && user.uid == listeningToUid) {
            // Same account, e.g. just verified: re-emit, no new listener.
            if (lastProfile != null) emit();
            return;
          }
          profileSub?.cancel();
          profileSub = null;
          lastProfile = null;
          listeningToUid = user?.uid;
          if (user == null) {
            controller.add(null);
            return;
          }
          profileSub = _userDoc(user.uid).snapshots().listen((snapshot) {
            lastProfile = snapshot.data();
            emit();
          }, onError: controller.addError);
        }, onError: controller.addError);
      },
      onCancel: () async {
        await profileSub?.cancel();
        await authSub?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Future<Result<AppUser>> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = credential.user!.uid;
      final data = (await _userDoc(uid).get()).data();
      if (data == null) {
        // Signed in to Auth but no profile: sign out again, otherwise the
        // app is stuck "signed in" with nowhere to route to.
        await _auth.signOut();
        return const Failure(
          AppException(
            'No profile found for this account.',
            code: 'missing-profile',
          ),
        );
      }
      return Success(
        AppUser.fromMap(
          uid,
          data,
          emailVerified: credential.user!.emailVerified,
        ),
      );
    } on FirebaseAuthException catch (e) {
      return Failure(AppException(_messageForAuthError(e), code: e.code));
    } catch (_) {
      // E.g. the profile read failed after Auth sign-in succeeded.
      await _auth.signOut();
      return const Failure(
        AppException('Something went wrong. Please try again.'),
      );
    }
  }

  @override
  Future<Result<AppUser>> signUp({
    required String name,
    required String email,
    required String password,
    required bool marketingOptIn,
  }) async {
    // Step 1: create the Auth account.
    final User user;
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      user = credential.user!;
    } on FirebaseAuthException catch (e) {
      return Failure(AppException(_messageForAuthError(e), code: e.code));
    } catch (_) {
      return const Failure(
        AppException('Something went wrong. Please try again.'),
      );
    }

    // Step 2: save the profile. If this fails, delete the account from
    // step 1, so the email isn't left "in use" with no profile and the
    // user can simply try again.
    final appUser = AppUser(
      uid: user.uid,
      // Use the email as Firebase Auth stored it, not as typed: the
      // security rules require it to match the account's email exactly.
      email: user.email ?? email,
      role: UserRole.customer,
      stampCount: 0,
      marketingOptIn: marketingOptIn,
      name: name.trim(),
    );
    final AppUser saved;
    try {
      await user.updateDisplayName(name);
      saved = await _createProfile(appUser);
    } catch (_) {
      await _undoSignUp(user);
      return const Failure(
        AppException(
          "Couldn't finish creating your account. Please try again.",
          code: 'profile-write-failed',
        ),
      );
    }

    // Step 3: send the verification link. Not fatal if it fails: the
    // "Check your email" screen has a Resend button.
    try {
      await user.sendEmailVerification();
    } catch (_) {}

    return Success(saved);
  }

  /// Saves a new profile together with a fresh customer code, in one
  /// batch (the rules require both or neither). If the code is already
  /// taken the rules reject the batch, so try again with another one.
  /// Returns the profile with its code.
  Future<AppUser> _createProfile(AppUser draft) async {
    const attempts = 3;
    for (var attempt = 1; ; attempt++) {
      final code = CustomerCode.generate();
      final withCode = draft.withCustomerCode(code);
      final batch = _firestore.batch()
        ..set(_userDoc(draft.uid), {
          ...withCode.toMap(),
          // Set by Firestore's clock, not the phone's (which can be wrong).
          'createdAt': FieldValue.serverTimestamp(),
        })
        ..set(_codeDoc(code), {
          'uid': draft.uid,
          'createdAt': FieldValue.serverTimestamp(),
        });
      try {
        await batch.commit();
        return withCode;
      } on FirebaseException catch (e) {
        final maybeCodeClash = e.code == 'permission-denied';
        if (!maybeCodeClash || attempt == attempts) rethrow;
      }
    }
  }

  @override
  Future<Result<String>> ensureCustomerCode() async {
    final user = _auth.currentUser;
    if (user == null) {
      return const Failure(AppException('Please sign in again.'));
    }
    try {
      final existing = (await _userDoc(user.uid).get()).data();
      final current = existing?['customerCode'] as String?;
      if (current != null) return Success(current);

      // Older profile without a code: add one (same clash retry).
      const attempts = 3;
      for (var attempt = 1; ; attempt++) {
        final code = CustomerCode.generate();
        final batch = _firestore.batch()
          ..update(_userDoc(user.uid), {'customerCode': code})
          ..set(_codeDoc(code), {
            'uid': user.uid,
            'createdAt': FieldValue.serverTimestamp(),
          });
        try {
          await batch.commit();
          return Success(code);
        } on FirebaseException catch (e) {
          if (e.code != 'permission-denied' || attempt == attempts) rethrow;
        }
      }
    } catch (_) {
      return const Failure(
        AppException("Couldn't create your loyalty code. Please try again."),
      );
    }
  }

  /// Deletes a just-created account whose profile couldn't be saved.
  /// A fresh account can always delete itself; if even that fails
  /// (e.g. no connection), at least sign out so the app isn't stuck.
  Future<void> _undoSignUp(User user) async {
    try {
      await user.delete();
    } catch (_) {
      await _auth.signOut();
    }
  }

  @override
  Future<Result<void>> sendPasswordResetEmail({required String email}) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
      return const Success(null);
    } on FirebaseAuthException catch (e) {
      // Same answer as success: don't reveal whether the email is
      // registered.
      if (e.code == 'user-not-found') return const Success(null);
      return Failure(AppException(_messageForAuthError(e), code: e.code));
    } catch (_) {
      return const Failure(
        AppException('Something went wrong. Please try again.'),
      );
    }
  }

  @override
  Future<Result<void>> resendVerificationEmail() async {
    final user = _auth.currentUser;
    if (user == null) {
      return const Failure(AppException('Please sign in again.'));
    }
    try {
      await user.sendEmailVerification();
      return const Success(null);
    } on FirebaseAuthException catch (e) {
      return Failure(AppException(_messageForAuthError(e), code: e.code));
    } catch (_) {
      return const Failure(
        AppException('Something went wrong. Please try again.'),
      );
    }
  }

  @override
  Future<void> refreshEmailVerified() async {
    try {
      // reload() fetches the latest account info; userChanges() then
      // fires if emailVerified changed.
      await _auth.currentUser?.reload();
    } catch (_) {
      // Offline etc. — the next check will try again.
    }
  }

  @override
  Future<Result<AppUser>> signInWithGoogle() async {
    final User user;
    try {
      final credential = await _googleSignInFlow(_auth);
      if (credential == null) {
        return const Failure(
          AppException('Google sign-in was cancelled.', code: 'cancelled'),
        );
      }
      user = credential.user!;
    } on FirebaseAuthException catch (e) {
      return Failure(AppException(_messageForAuthError(e), code: e.code));
    } catch (_) {
      return const Failure(
        AppException("Couldn't sign in with Google. Please try again."),
      );
    }

    try {
      final doc = _userDoc(user.uid);
      final existing = (await doc.get()).data();
      if (existing != null) {
        return Success(
          AppUser.fromMap(
            user.uid,
            existing,
            emailVerified: user.emailVerified,
          ),
        );
      }

      // First time with Google: create a customer profile. Marketing
      // starts off — they can opt in later from their profile.
      final appUser = AppUser(
        uid: user.uid,
        email: user.email ?? '',
        role: UserRole.customer,
        stampCount: 0,
        marketingOptIn: false,
        name: user.displayName ?? '',
        emailVerified: user.emailVerified,
      );
      return Success(await _createProfile(appUser));
    } catch (_) {
      // Signed in to Auth but no usable profile: sign out so the app
      // isn't stuck. (Don't delete — it may be an existing account.)
      await signOut();
      return const Failure(
        AppException("Couldn't load your account. Please try again."),
      );
    }
  }

  @override
  Future<Result<void>> updateMarketingOptIn(bool optIn) async {
    final user = _auth.currentUser;
    if (user == null) {
      return const Failure(AppException('Please sign in again.'));
    }
    try {
      await _userDoc(user.uid).update({'marketingOptIn': optIn});
      return const Success(null);
    } catch (_) {
      return const Failure(
        AppException("Couldn't save that. Please try again."),
      );
    }
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    // Also forget the Google account on phones, so next time the user
    // can pick a different one.
    if (!kIsWeb && _googleInit != null) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
  }

  String _messageForAuthError(FirebaseAuthException e) {
    return switch (e.code) {
      'invalid-email' => 'That email address looks invalid.',
      'user-disabled' => 'This account has been disabled.',
      'user-not-found' ||
      'wrong-password' ||
      'invalid-credential' => 'Incorrect email or password.',
      'email-already-in-use' => 'An account already exists for that email.',
      'weak-password' => 'Choose a stronger password (at least 6 characters).',
      'too-many-requests' => 'Too many attempts. Please wait and try again.',
      'network-request-failed' => 'No connection. Check your internet.',
      'account-exists-with-different-credential' =>
        'This email already has an account. Sign in with your password.',
      _ => 'Something went wrong. Please try again.',
    };
  }
}
