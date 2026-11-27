// Tests for the customer app: Home, Show my code, and the four tabs behind
// the floating glass nav.

import 'package:cafe_loyalty_app/core/constants.dart';
import 'package:cafe_loyalty_app/features/auth/sign_in_screen.dart';
import 'package:cafe_loyalty_app/features/customer/customer_code_screen.dart';
import 'package:cafe_loyalty_app/features/customer/customer_home_screen.dart';
import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:cafe_loyalty_app/models/ledger_entry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_loyalty_repository.dart';
import 'helpers/pump_router.dart';

AppUser alice({
  int stamps = 3,
  String? code = 'K7QM3XRA',
  bool optIn = false,
}) => AppUser(
  uid: 'alice',
  email: 'alice@example.com',
  role: UserRole.customer,
  stampCount: stamps,
  marketingOptIn: optIn,
  name: 'Alice',
  emailVerified: true,
  customerCode: code,
);

Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.bySemanticsLabel(label));
  await tester.pumpAndSettle();
}

void main() {
  group('Home', () {
    testWidgets('greets by name and shows stamp progress', (tester) async {
      await pumpRouter(tester, FakeAuthRepository(signedInAs: alice()));

      expect(find.text('Hi, Alice'), findsOneWidget);
      expect(find.text('DEMO CAFÉ'), findsOneWidget); // from CafeConfig
      expect(find.text('3 / 8'), findsOneWidget);
      expect(find.bySemanticsLabel('3 of 8 stamps'), findsOneWidget);
      expect(find.text('5 more stamps until your free drink'), findsOneWidget);
    });

    testWidgets('8+ stamps: free drink ready, leftovers carry over', (
      tester,
    ) async {
      await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: alice(stamps: 11)),
      );

      expect(find.textContaining('You have 1 free drink!'), findsOneWidget);
      expect(find.bySemanticsLabel('3 of 8 stamps'), findsOneWidget);
    });
  });

  group('Show my code', () {
    testWidgets('full screen QR and written code; Back returns Home', (
      tester,
    ) async {
      await pumpRouter(tester, FakeAuthRepository(signedInAs: alice()));

      await tester.tap(find.text('Show my code'));
      await tester.pumpAndSettle();

      expect(find.byType(CustomerCodeScreen), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.text('K7QM-3XRA'), findsOneWidget);
      expect(find.text('3 / 8 stamps collected'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(CustomerHomeScreen), findsOneWidget);
    });

    testWidgets('older account without a code gets one', (tester) async {
      final fake = FakeAuthRepository(signedInAs: alice(code: null));
      final router = await pumpRouter(tester, fake);

      router.go(Routes.customerCode);
      await tester.pumpAndSettle();

      expect(fake.codesCreated, 1);
      expect(find.text('H4ZP-9WNE'), findsOneWidget);
    });
  });

  group('tabs', () {
    testWidgets('the nav switches between all four tabs', (tester) async {
      await pumpRouter(tester, FakeAuthRepository(signedInAs: alice()));

      await tapTab(tester, 'Menu');
      expect(find.text('Our menu is coming soon'), findsOneWidget);

      await tapTab(tester, 'Rewards');
      expect(find.text('Recent activity'), findsOneWidget);

      await tapTab(tester, 'Profile');
      expect(find.text('alice@example.com'), findsOneWidget);

      await tapTab(tester, 'Home');
      expect(find.text('Hi, Alice'), findsOneWidget);
    });

    testWidgets('Rewards: progress, nothing yet, recent stamps', (
      tester,
    ) async {
      final loyalty = FakeLoyaltyRepository()
        ..history = [
          LedgerEntry(
            id: 'b',
            type: 'stamp',
            quantity: 2,
            createdAt: DateTime(2026, 11, 24, 14, 5),
          ),
          LedgerEntry(
            id: 'r2',
            type: 'redeem',
            quantity: -16,
            createdAt: DateTime(2026, 11, 24, 16),
          ),
          LedgerEntry(
            id: 'r',
            type: 'redeem',
            quantity: -8,
            createdAt: DateTime(2026, 11, 24, 15),
          ),
          const LedgerEntry(
            id: 'a',
            type: 'stamp',
            quantity: 1,
            createdAt: null,
          ),
        ];
      final router = await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: alice()),
        loyalty: loyalty,
      );

      router.go(Routes.customerRewards);
      await tester.pumpAndSettle();

      expect(find.text('5 more stamps to go'), findsOneWidget);
      expect(find.text('Nothing to redeem yet'), findsOneWidget);
      expect(find.text('2 stamps added'), findsOneWidget);
      expect(find.text('+2'), findsOneWidget);
      expect(find.text('Stamp added'), findsOneWidget);
      expect(find.text('Just now'), findsOneWidget);
      expect(find.text('Free drink redeemed'), findsOneWidget);
      expect(find.text('2 free drinks redeemed'), findsOneWidget);
      expect(find.text('−16'), findsOneWidget);
      expect(find.text('−8'), findsOneWidget);
    });

    testWidgets('Rewards: a free drink ready', (tester) async {
      final router = await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: alice(stamps: 9)),
      );

      router.go(Routes.customerRewards);
      await tester.pumpAndSettle();

      expect(find.text('1 free drink ready'), findsOneWidget);
      expect(find.textContaining('No stamps yet'), findsOneWidget);
    });

    testWidgets('Profile: marketing switch saves; sign out', (tester) async {
      final fake = FakeAuthRepository(signedInAs: alice());
      final router = await pumpRouter(tester, fake);
      router.go(Routes.customerProfile);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      final switchTile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(switchTile.value, isTrue);

      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
    });
  });
}
