// Tests for FirebaseAuthRepository, using fake Firebase Auth and a fake
// Firestore that run in memory — no network, no real project.

import 'package:cafe_loyalty_app/core/customer_code.dart';
import 'package:cafe_loyalty_app/core/result.dart';
import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:cafe_loyalty_app/services/auth_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

/// Rules for the fake Firestore that refuse every write (reads stay
/// allowed so the test can check what was saved) — simulates the profile
/// save failing after the Auth account was already created.
/// (The fake's rules parser doesn't accept a `rules_version` line.)
const _denyWritesRules = '''
service cloud.firestore {
  match /databases/{database}/documents {
    match /{document=**} {
      allow read: if true;
      allow write: if false;
    }
  }
}
''';

/// Checks [code] is a valid customer code whose customerCodes doc
/// points back to [uid].
Future<void> expectCodeBelongsTo(
  FakeFirebaseFirestore firestore,
  Object? code,
  String uid,
) async {
  expect(code, isA<String>());
  expect(CustomerCode.isValid(code! as String), isTrue);
  final codeDoc = (await firestore.doc("customerCodes/$code").get()).data();
  expect(codeDoc?["uid"], uid);
}

/// The error a [Result] failed with (fails the test if it succeeded).
AppException errorOf(Result<AppUser> result) => result.fold(
  onSuccess: (_) => fail('Expected a Failure'),
  onFailure: (error) => error,
);

void main() {
  group('signUp', () {
    test('creates a customer profile with no stamps', () async {
      final auth = MockFirebaseAuth();
      final firestore = FakeFirebaseFirestore();
      final repo = FirebaseAuthRepository(auth: auth, firestore: firestore);

      final result = await repo.signUp(
        name: 'Alice',
        email: 'alice@example.com',
        password: 'secret123',
        marketingOptIn: true,
      );

      expect(result.isSuccess, isTrue);
      final uid = auth.currentUser!.uid;
      final saved = (await firestore.doc('users/$uid').get()).data()!;
      expect(saved['role'], 'customer');
      expect(saved['stampCount'], 0);
      expect(saved['marketingOptIn'], isTrue);
      expect(saved['email'], 'alice@example.com');
      expect(saved['name'], 'Alice');
      expect(saved['createdAt'], isNotNull);
      await expectCodeBelongsTo(firestore, saved['customerCode'], uid);
    });

    test(
      'if the profile cannot be saved, fails and leaves no profile',
      () async {
        final auth = MockFirebaseAuth();
        final firestore = FakeFirebaseFirestore(
          securityRules: _denyWritesRules,
          authObject: auth.authForFakeFirestore,
        );
        final repo = FirebaseAuthRepository(auth: auth, firestore: firestore);

        final result = await repo.signUp(
          name: 'Alice',
          email: 'alice@example.com',
          password: 'secret123',
          marketingOptIn: false,
        );

        expect(errorOf(result).code, 'profile-write-failed');
        final saved = await firestore.collection('users').get();
        expect(saved.docs, isEmpty);
      },
    );

    test('email already in use → friendly message', () async {
      final auth = MockFirebaseAuth();
      whenCalling(
        Invocation.method(#createUserWithEmailAndPassword, null),
      ).on(auth).thenThrow(FirebaseAuthException(code: 'email-already-in-use'));
      final repo = FirebaseAuthRepository(
        auth: auth,
        firestore: FakeFirebaseFirestore(),
      );

      final result = await repo.signUp(
        name: 'Alice',
        email: 'alice@example.com',
        password: 'secret123',
        marketingOptIn: false,
      );

      expect(
        errorOf(result).message,
        'An account already exists for that email.',
      );
    });
  });

  group('signIn', () {
    final user = MockUser(uid: 'u1', email: 'owner@example.com');

    test('returns the profile with its role', () async {
      final firestore = FakeFirebaseFirestore();
      await firestore.doc('users/u1').set({
        'email': 'owner@example.com',
        'role': 'owner',
        'stampCount': 0,
        'marketingOptIn': false,
      });
      final repo = FirebaseAuthRepository(
        auth: MockFirebaseAuth(mockUser: user),
        firestore: firestore,
      );

      final result = await repo.signIn(
        email: 'owner@example.com',
        password: 'secret123',
      );

      final signedIn = result.fold(
        onSuccess: (u) => u,
        onFailure: (e) => fail('Unexpected failure: $e'),
      );
      expect(signedIn.role, UserRole.owner);
    });

    test('no profile → fails and signs out again', () async {
      final auth = MockFirebaseAuth(mockUser: user);
      final repo = FirebaseAuthRepository(
        auth: auth,
        firestore: FakeFirebaseFirestore(),
      );

      final result = await repo.signIn(
        email: 'owner@example.com',
        password: 'secret123',
      );

      expect(errorOf(result).code, 'missing-profile');
      expect(auth.currentUser, isNull);
    });
  });

  group('sendPasswordResetEmail', () {
    FirebaseAuthRepository repoThatThrows(String code) {
      final auth = MockFirebaseAuth();
      whenCalling(
        Invocation.method(#sendPasswordResetEmail, null),
      ).on(auth).thenThrow(FirebaseAuthException(code: code));
      return FirebaseAuthRepository(
        auth: auth,
        firestore: FakeFirebaseFirestore(),
      );
    }

    test('succeeds when the email is sent', () async {
      final repo = FirebaseAuthRepository(
        auth: MockFirebaseAuth(),
        firestore: FakeFirebaseFirestore(),
      );
      final result = await repo.sendPasswordResetEmail(email: 'a@b.com');
      expect(result.isSuccess, isTrue);
    });

    test('unknown email still "succeeds" (no account enumeration)', () async {
      final result = await repoThatThrows(
        'user-not-found',
      ).sendPasswordResetEmail(email: 'nobody@example.com');
      expect(result.isSuccess, isTrue);
    });

    test('invalid email → friendly message', () async {
      final result = await repoThatThrows(
        'invalid-email',
      ).sendPasswordResetEmail(email: 'not-an-email');
      final error = result.fold(
        onSuccess: (_) => fail('Expected a Failure'),
        onFailure: (e) => e,
      );
      expect(error.message, 'That email address looks invalid.');
    });
  });

  group('authStateChanges', () {
    Future<FakeFirebaseFirestore> firestoreWithProfile() async {
      final firestore = FakeFirebaseFirestore();
      await firestore.doc('users/u1').set({
        'email': 'alice@example.com',
        'role': 'customer',
        'stampCount': 0,
        'marketingOptIn': false,
      });
      return firestore;
    }

    test('signed out at app start → emits null (splash must end)', () async {
      final repo = FirebaseAuthRepository(
        auth: MockFirebaseAuth(), // not signed in
        firestore: FakeFirebaseFirestore(),
      );

      final first = await repo.authStateChanges().first.timeout(
        const Duration(seconds: 2),
      );
      expect(first, isNull);
    });

    test('carries emailVerified from Firebase Auth', () async {
      final repo = FirebaseAuthRepository(
        auth: MockFirebaseAuth(
          signedIn: true,
          mockUser: MockUser(
            uid: 'u1',
            email: 'alice@example.com',
            isEmailVerified: false,
          ),
        ),
        firestore: await firestoreWithProfile(),
      );

      final user = await repo.authStateChanges().firstWhere((u) => u != null);
      expect(user!.emailVerified, isFalse);
    });

    test(
      'emits null on sign-out while the profile is being listened to',
      () async {
        final auth = MockFirebaseAuth(
          signedIn: true,
          mockUser: MockUser(uid: 'u1', email: 'alice@example.com'),
        );
        final repo = FirebaseAuthRepository(
          auth: auth,
          firestore: await firestoreWithProfile(),
        );
        final states = <AppUser?>[];
        final sub = repo.authStateChanges().listen(states.add);

        await pumpEventQueue();
        expect(states.last, isNotNull);

        await auth.signOut();
        await pumpEventQueue();
        expect(states.last, isNull);

        await sub.cancel();
      },
    );
  });

  group('signInWithGoogle', () {
    final googleUser = MockUser(
      uid: 'g1',
      email: 'gina@gmail.com',
      displayName: 'Gina',
      isEmailVerified: true,
    );

    /// A fake Google flow that just signs in to the mock Firebase Auth.
    Future<UserCredential?> fakeGoogle(FirebaseAuth auth) =>
        auth.signInWithCredential(GoogleAuthProvider.credential(idToken: 't'));

    test('first time: creates a customer profile, marketing off', () async {
      final firestore = FakeFirebaseFirestore();
      final repo = FirebaseAuthRepository(
        auth: MockFirebaseAuth(mockUser: googleUser),
        firestore: firestore,
        googleSignInFlow: fakeGoogle,
      );

      final result = await repo.signInWithGoogle();

      expect(result.isSuccess, isTrue);
      final saved = (await firestore.doc('users/g1').get()).data()!;
      expect(saved['role'], 'customer');
      expect(saved['marketingOptIn'], isFalse);
      expect(saved['name'], 'Gina');
      expect(saved['email'], 'gina@gmail.com');
      await expectCodeBelongsTo(firestore, saved['customerCode'], 'g1');
    });

    test('existing profile is kept, not overwritten', () async {
      final firestore = FakeFirebaseFirestore();
      await firestore.doc('users/g1').set({
        'email': 'gina@gmail.com',
        'role': 'owner',
        'stampCount': 3,
        'marketingOptIn': true,
      });
      final repo = FirebaseAuthRepository(
        auth: MockFirebaseAuth(mockUser: googleUser),
        firestore: firestore,
        googleSignInFlow: fakeGoogle,
      );

      final result = await repo.signInWithGoogle();

      final user = result.fold(
        onSuccess: (u) => u,
        onFailure: (e) => fail('Unexpected failure: $e'),
      );
      expect(user.role, UserRole.owner);
      expect(user.emailVerified, isTrue);
      final saved = (await firestore.doc('users/g1').get()).data()!;
      expect(saved['stampCount'], 3);
    });

    test('cancelled → Failure with code "cancelled"', () async {
      final repo = FirebaseAuthRepository(
        auth: MockFirebaseAuth(),
        firestore: FakeFirebaseFirestore(),
        googleSignInFlow: (_) async => null,
      );

      final result = await repo.signInWithGoogle();

      final error = result.fold(
        onSuccess: (_) => fail('Expected a Failure'),
        onFailure: (e) => e,
      );
      expect(error.code, 'cancelled');
    });
  });

  group("ensureCustomerCode", () {
    final user = MockUser(uid: "u1", email: "old@example.com");

    test("returns the existing code without changing it", () async {
      final firestore = FakeFirebaseFirestore();
      await firestore.doc("users/u1").set({
        "email": "old@example.com",
        "role": "customer",
        "stampCount": 0,
        "marketingOptIn": false,
        "customerCode": "K7QM3XRA",
      });
      final repo = FirebaseAuthRepository(
        auth: MockFirebaseAuth(signedIn: true, mockUser: user),
        firestore: firestore,
      );

      final result = await repo.ensureCustomerCode();

      expect(
        result.fold(onSuccess: (c) => c, onFailure: (e) => fail("$e")),
        "K7QM3XRA",
      );
      expect((await firestore.collection("customerCodes").get()).docs, isEmpty);
    });

    test("adds a code to a profile made before codes existed", () async {
      final firestore = FakeFirebaseFirestore();
      await firestore.doc("users/u1").set({
        "email": "old@example.com",
        "role": "customer",
        "stampCount": 0,
        "marketingOptIn": false,
      });
      final repo = FirebaseAuthRepository(
        auth: MockFirebaseAuth(signedIn: true, mockUser: user),
        firestore: firestore,
      );

      final result = await repo.ensureCustomerCode();

      final code = result.fold(
        onSuccess: (c) => c,
        onFailure: (e) => fail("$e"),
      );
      final saved = (await firestore.doc("users/u1").get()).data()!;
      expect(saved["customerCode"], code);
      await expectCodeBelongsTo(firestore, code, "u1");
    });
  });
}
