// Tests for "Delete my account": the dialog, and the repository deleting
// exactly the customer's own data.

import 'package:cafe_loyalty_app/core/constants.dart';
import 'package:cafe_loyalty_app/features/auth/sign_in_screen.dart';
import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:cafe_loyalty_app/services/privacy_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_privacy_repository.dart';
import 'helpers/pump_router.dart';

AppUser alice({int stamps = 11}) => AppUser(
  uid: 'alice',
  email: 'alice@example.com',
  role: UserRole.customer,
  stampCount: stamps,
  marketingOptIn: false,
  name: 'Alice',
  emailVerified: true,
  customerCode: 'K7QM3XRA',
);

Future<(FakeAuthRepository, FakePrivacyRepository)> openDelete(
  WidgetTester tester, {
  bool withPassword = true,
}) async {
  final auth = FakeAuthRepository(signedInAs: alice());
  final privacy = FakePrivacyRepository(signsInWithPassword: withPassword)
    ..onDeleted = () => auth.emit(null); // deleting signs you out
  final router = await pumpRouter(tester, auth, privacy: privacy);
  router.go(Routes.customerProfile);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Delete my account'));
  await tester.tap(find.text('Delete my account'));
  await tester.pumpAndSettle();
  return (auth, privacy);
}

void main() {
  group('the dialog', () {
    testWidgets('says what will be lost', (tester) async {
      await openDelete(tester);
      expect(
        find.textContaining(
          'You will lose your 11 stamps, including 1 free '
          'drink',
        ),
        findsOneWidget,
      );
    });

    testWidgets('wrong password: stays, says why, deletes nothing', (
      tester,
    ) async {
      final (_, privacy) = await openDelete(tester);

      await tester.enterText(find.byType(TextField), 'nope');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.text("That password isn't right."), findsOneWidget);
      expect(privacy.deletions, 0);
    });

    testWidgets('right password: deleted, back to sign-in', (tester) async {
      final (_, privacy) = await openDelete(tester);

      await tester.enterText(find.byType(TextField), 'secret123');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(privacy.deletions, 1);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text('Your account has been deleted.'), findsOneWidget);
    });

    testWidgets('"Keep my account" closes without deleting', (tester) async {
      final (_, privacy) = await openDelete(tester);

      await tester.tap(find.text('Keep my account'));
      await tester.pumpAndSettle();

      expect(privacy.deletions, 0);
      expect(find.text('Delete your account?'), findsNothing);
    });

    testWidgets('Google accounts: no password, re-confirm with Google', (
      tester,
    ) async {
      await openDelete(tester, withPassword: false);
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('sign in with Google again'), findsOneWidget);
    });
  });

  group('FirebasePrivacyRepository.deleteMyAccount', () {
    late MockFirebaseAuth auth;
    late FakeFirebaseFirestore firestore;
    late String uid;

    setUp(() async {
      auth = MockFirebaseAuth();
      // A real email/password account (providerId 'password').
      final credential = await auth.createUserWithEmailAndPassword(
        email: 'alice@example.com',
        password: 'secret123',
      );
      uid = credential.user!.uid;
      firestore = FakeFirebaseFirestore();
      await firestore.doc('users/$uid').set({
        'role': 'customer',
        'customerCode': 'K7QM3XRA',
      });
      await firestore.doc('customerCodes/K7QM3XRA').set({'uid': uid});
      await firestore.doc('users/$uid/days/2026-11-24').set({'stamps': 2});
      await firestore.doc('users/$uid/days/2026-11-25').set({'stamps': 3});
      await firestore.doc('stampLedger/s1').set({'uid': uid, 'quantity': 3});
      // Someone else's data must not be touched.
      await firestore.doc('users/bob').set({'role': 'customer'});
      await firestore.doc('customerCodes/H4ZP9WNE').set({'uid': 'bob'});
    });

    FirebasePrivacyRepository repo({GoogleReauth? google}) =>
        FirebasePrivacyRepository(
          auth: auth,
          firestore: firestore,
          googleReauth: google ?? (_) async => true,
        );

    Future<bool> exists(String path) async =>
        (await firestore.doc(path).get()).exists;

    test(
      'deletes the profile, code and day counters; keeps the rest',
      () async {
        final result = await repo().deleteMyAccount(password: 'secret123');

        expect(result.isSuccess, isTrue);
        expect(await exists('users/$uid'), isFalse);
        expect(await exists('customerCodes/K7QM3XRA'), isFalse);
        expect(await exists('users/$uid/days/2026-11-24'), isFalse);
        expect(await exists('users/$uid/days/2026-11-25'), isFalse);
        // Stamp history stays (only a random id that leads nowhere now).
        expect(await exists('stampLedger/s1'), isTrue);
        expect(await exists('users/bob'), isTrue);
        expect(await exists('customerCodes/H4ZP9WNE'), isTrue);
      },
    );

    test('asks for the password first', () async {
      final result = await repo().deleteMyAccount();

      expect(result.isFailure, isTrue);
      expect(await exists('users/$uid'), isTrue);
    });

    test('wrong password: friendly message, nothing deleted', () async {
      whenCalling(Invocation.method(#reauthenticateWithCredential, null))
          .on(auth.currentUser!)
          .thenThrow(FirebaseAuthException(code: 'wrong-password'));

      final result = await repo().deleteMyAccount(password: 'nope');

      expect(
        result.fold(onSuccess: (_) => '', onFailure: (e) => e.message),
        "That password isn't right.",
      );
      expect(await exists('users/$uid'), isTrue);
    });

    test(
      'Google account: cancelling the Google check deletes nothing',
      () async {
        // Google accounts have no 'password' sign-in method.
        final googleAuth = MockFirebaseAuth(
          signedIn: true,
          mockUser: MockUser(uid: 'g1', email: 'g@gmail.com'),
        );
        await firestore.doc('users/g1').set({'role': 'customer'});

        final result = await FirebasePrivacyRepository(
          auth: googleAuth,
          firestore: firestore,
          googleReauth: (_) async => false,
        ).deleteMyAccount();

        expect(result.isFailure, isTrue);
        expect(await exists('users/g1'), isTrue);
      },
    );
  });
}
