// Tests for the privacy features: the policy page, its links, and
// "Download my data".

import 'dart:convert';

import 'package:cafe_loyalty_app/core/constants.dart';
import 'package:cafe_loyalty_app/features/legal/privacy_policy_screen.dart';
import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:cafe_loyalty_app/services/privacy_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_privacy_repository.dart';
import 'helpers/pump_router.dart';

void main() {
  group('privacy policy page', () {
    testWidgets('anyone can open it, even signed out', (tester) async {
      final router = await pumpRouter(tester, FakeAuthRepository());
      router.go(Routes.privacy);
      await tester.pumpAndSettle();

      expect(find.byType(PrivacyPolicyScreen), findsOneWidget);
      // Filled in from CafeConfig.legal.
      expect(find.textContaining('Demo Café Ltd'), findsOneWidget);
      expect(find.textContaining('privacy@example.com'), findsWidgets);
    });

    testWidgets('signed-in customers can open it from Profile', (tester) async {
      final router = await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: testUser(UserRole.customer)),
      );
      router.go(Routes.customerProfile);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Privacy policy'));
      await tester.pumpAndSettle();
      expect(find.byType(PrivacyPolicyScreen), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Download my data'), findsOneWidget);
    });

    testWidgets('sign-up links to it', (tester) async {
      final router = await pumpRouter(tester, FakeAuthRepository());
      router.go(Routes.signUp);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.textContaining('privacy policy'));
      await tester.tap(find.textContaining('privacy policy'));
      await tester.pumpAndSettle();
      expect(find.byType(PrivacyPolicyScreen), findsOneWidget);
    });
  });

  testWidgets('Download my data shows the export and copies it', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final router = await pumpRouter(
      tester,
      FakeAuthRepository(signedInAs: testUser(UserRole.customer)),
      privacy: FakePrivacyRepository(export: '{"profile": {"name": "Alice"}}'),
    );
    router.go(Routes.customerProfile);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Download my data'));
    await tester.pumpAndSettle();
    expect(find.text('{"profile": {"name": "Alice"}}'), findsOneWidget);

    await tester.tap(find.text('Copy my data'));
    await tester.pumpAndSettle();
    expect(copied, '{"profile": {"name": "Alice"}}');
    expect(find.text('Copied'), findsOneWidget);
  });

  test('exportMyData gathers profile, daily counts and history', () async {
    final firestore = FakeFirebaseFirestore();
    final auth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: 'alice', email: 'alice@example.com'),
    );
    await firestore.doc('users/alice').set({
      'email': 'alice@example.com',
      'name': 'Alice',
      'role': 'customer',
      'stampCount': 3,
      'marketingOptIn': false,
      'customerCode': 'K7QM3XRA',
      'lastLedgerId': 'internal',
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 11, 1, 9)),
    });
    await firestore.doc('users/alice/days/2026-11-25').set({'stamps': 3});
    await firestore.collection('stampLedger').add({
      'uid': 'alice',
      'type': 'stamp',
      'quantity': 3,
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 11, 25, 9)),
    });
    await firestore.collection('stampLedger').add({
      'uid': 'bob', // someone else's: must not be included
      'type': 'stamp',
      'quantity': 1,
    });

    final result = await FirebasePrivacyRepository(
      auth: auth,
      firestore: firestore,
    ).exportMyData();
    final json = result.fold(
      onSuccess: (j) => jsonDecode(j) as Map<String, dynamic>,
      onFailure: (e) => fail('$e'),
    );

    expect(json['account']['email'], 'alice@example.com');
    expect(json['profile']['name'], 'Alice');
    expect(json['profile']['customerCode'], 'K7QM3XRA');
    expect(json['profile']['createdAt'], '2026-11-01T09:00:00.000Z');
    expect(json['profile'].containsKey('lastLedgerId'), isFalse);
    expect(json['stampsPerDay'], {'2026-11-25': 3});
    expect(json['history'], hasLength(1));
    expect(json['history'][0]['stamps'], 3);
  });
}
