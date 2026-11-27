import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../core/constants.dart';
import '../core/result.dart';
import 'auth_repository.dart' show googleCredentialFromDevice;

/// The customer's UK GDPR rights in the app: a copy of their data, and
/// deleting their account. Touches only the signed-in user's own data, as
/// firestore.rules allow.
abstract interface class PrivacyRepository {
  /// Everything the app holds about the signed-in user, as pretty JSON.
  Future<Result<String>> exportMyData();

  /// True if the user signs in with email + password (so "Delete my
  /// account" asks for the password); false for Google accounts.
  bool get signsInWithPassword;

  /// Deletes the signed-in customer's account and data: their customer
  /// code, daily counters, profile, then the login itself. Firebase needs a
  /// recent sign-in first, so this re-confirms with [password] (email
  /// accounts) or a Google sign-in (Google accounts).
  ///
  /// Stamp history is kept for the café's records, but only under a
  /// random id that no longer leads to anyone.
  Future<Result<void>> deleteMyAccount({String? password});
}

/// Re-confirms a Google account before deleting it. Swappable for tests.
typedef GoogleReauth = Future<bool> Function(User user);

/// The real one: a Firebase popup on web, the system picker on phones.
/// Returns false if the user cancelled.
Future<bool> defaultGoogleReauth(User user) async {
  if (kIsWeb) {
    await user.reauthenticateWithPopup(GoogleAuthProvider());
    return true;
  }
  final credential = await googleCredentialFromDevice();
  if (credential == null) return false;
  await user.reauthenticateWithCredential(credential);
  return true;
}

class FirebasePrivacyRepository implements PrivacyRepository {
  FirebasePrivacyRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    GoogleReauth googleReauth = defaultGoogleReauth,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance,
       _googleReauth = googleReauth;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final GoogleReauth _googleReauth;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _firestore.collection(FirestoreCollections.users).doc(uid);

  @override
  Future<Result<String>> exportMyData() async {
    final user = _auth.currentUser;
    if (user == null) {
      return const Failure(AppException('Please sign in again.'));
    }
    try {
      final userDoc = _userDoc(user.uid);
      final profile = (await userDoc.get()).data() ?? {};
      final days = await userDoc.collection(FirestoreCollections.days).get();
      final history = await _firestore
          .collection(FirestoreCollections.stampLedger)
          .where('uid', isEqualTo: user.uid)
          .get();

      final entries = [
        for (final doc in history.docs)
          {
            'type': doc.data()['type'],
            'stamps': doc.data()['quantity'],
            'at': _plain(doc.data()['createdAt']),
          },
      ]..sort((a, b) => '${a['at']}'.compareTo('${b['at']}'));

      final export = {
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
        'account': {
          'email': user.email,
          'signInMethods': [
            for (final provider in user.providerData) provider.providerId,
          ],
        },
        'profile': {
          for (final entry in profile.entries)
            // Internal bookkeeping, not about the person.
            if (entry.key != 'lastLedgerId') entry.key: _plain(entry.value),
        },
        'stampsPerDay': {
          for (final doc in days.docs) doc.id: doc.data()['stamps'],
        },
        'history': entries,
      };
      return Success(const JsonEncoder.withIndent('  ').convert(export));
    } catch (_) {
      return const Failure(
        AppException("Couldn't gather your data. Check your connection."),
      );
    }
  }

  /// Firestore types → plain JSON (dates as ISO 8601 text).
  static Object? _plain(Object? value) => switch (value) {
    Timestamp() => value.toDate().toUtc().toIso8601String(),
    _ => value,
  };

  @override
  bool get signsInWithPassword =>
      _auth.currentUser?.providerData.any(
        (provider) => provider.providerId == 'password',
      ) ??
      false;

  @override
  Future<Result<void>> deleteMyAccount({String? password}) async {
    final user = _auth.currentUser;
    if (user == null) {
      return const Failure(AppException('Please sign in again.'));
    }

    // 1. Re-confirm who this is (Firebase requires a recent sign-in, and it
    //    stops someone else wiping an unlocked phone).
    try {
      if (signsInWithPassword) {
        if (password == null || password.isEmpty) {
          return const Failure(
            AppException('Type your password to confirm.', code: 'password'),
          );
        }
        await user.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: user.email!, password: password),
        );
      } else if (!await _googleReauth(user)) {
        return const Failure(
          AppException(
            'Cancelled. Your account was not deleted.',
            code: 'cancelled',
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      const wrong = {'wrong-password', 'invalid-credential'};
      return Failure(
        AppException(
          wrong.contains(e.code)
              ? "That password isn't right."
              : "Couldn't confirm it's you. Please try again.",
          code: e.code,
        ),
      );
    }

    // 2. Delete their data (needs a connection: an erasure should really
    //    happen, not sit in a queue).
    try {
      final userDoc = _userDoc(user.uid);
      final code = (await userDoc.get()).data()?['customerCode'] as String?;
      final days = await userDoc.collection(FirestoreCollections.days).get();

      // A batch holds up to 500 writes: delete day counters in chunks,
      // then the code and the profile together last.
      const chunk = 400;
      for (var i = 0; i < days.docs.length; i += chunk) {
        final batch = _firestore.batch();
        for (final doc in days.docs.skip(i).take(chunk)) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
      final last = _firestore.batch();
      if (code != null) {
        last.delete(
          _firestore.collection(FirestoreCollections.customerCodes).doc(code),
        );
      }
      last.delete(userDoc);
      await last.commit();

      // 3. The login itself. Signs them out too.
      await user.delete();
      return const Success(null);
    } on FirebaseException catch (e) {
      return Failure(
        AppException(
          e.code == 'unavailable'
              ? 'No connection. Your account was not deleted; try again '
                    'when you are online.'
              : "Couldn't delete your account. Please try again.",
          code: e.code,
        ),
      );
    } catch (_) {
      return const Failure(
        AppException("Couldn't delete your account. Please try again."),
      );
    }
  }
}
