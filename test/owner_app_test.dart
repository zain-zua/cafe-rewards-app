// Tests for the owner area: the four tabs, today's numbers and the Till.

import 'package:cafe_loyalty_app/core/constants.dart';
import 'package:cafe_loyalty_app/features/auth/sign_in_screen.dart';
import 'package:cafe_loyalty_app/features/owner/owner_dashboard_screen.dart';
import 'package:cafe_loyalty_app/features/staff/staff_home_screen.dart';
import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:cafe_loyalty_app/models/ledger_entry.dart';
import 'package:cafe_loyalty_app/models/today_stats.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_owner_repository.dart';
import 'helpers/pump_router.dart';

FakeAuthRepository signedInOwner() =>
    FakeAuthRepository(signedInAs: testUser(UserRole.owner));

TodayStats busyDay() => TodayStats(
  day: '2026-11-25',
  stampsGiven: 42,
  freeDrinksRedeemed: 3,
  customersServed: 17,
  latest: [
    LedgerEntry(
      id: 'b',
      type: 'redeem',
      quantity: -16,
      createdAt: DateTime(2026, 11, 25, 14, 10),
    ),
    LedgerEntry(
      id: 'a',
      type: 'stamp',
      quantity: 2,
      createdAt: DateTime(2026, 11, 25, 14, 5),
    ),
  ],
);

Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.bySemanticsLabel(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('owner lands on Today with the live numbers', (tester) async {
    await pumpRouter(
      tester,
      signedInOwner(),
      owner: FakeOwnerRepository(today: busyDay(), customers: 250),
    );

    expect(find.byType(OwnerDashboardScreen), findsOneWidget);
    expect(find.bySemanticsLabel('Stamps given: 42'), findsOneWidget);
    expect(find.bySemanticsLabel('Free drinks redeemed: 3'), findsOneWidget);
    expect(find.bySemanticsLabel('Customers served: 17'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Customers signed up (all time): 250'),
      findsOneWidget,
    );
    expect(find.text('2 free drinks redeemed'), findsOneWidget);
    expect(find.text('2 stamps given'), findsOneWidget);
    expect(find.text('14:05'), findsOneWidget);
  });

  testWidgets('numbers update live as the till works', (tester) async {
    final owner = FakeOwnerRepository();
    await pumpRouter(tester, signedInOwner(), owner: owner);
    expect(find.textContaining('Nothing yet today'), findsOneWidget);

    owner.emit(busyDay());
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Stamps given: 42'), findsOneWidget);
  });

  testWidgets('tabs: Menu, Till (no Sign out there), Profile', (tester) async {
    await pumpRouter(tester, signedInOwner());

    await tapTab(tester, 'Menu');
    expect(find.textContaining('Start with a category'), findsOneWidget);

    await tapTab(tester, 'Till');
    expect(find.byType(StaffHomeScreen), findsOneWidget);
    expect(find.text('Till'), findsWidgets);
    expect(find.text('Sign out'), findsNothing);

    await tapTab(tester, 'Profile');
    expect(find.text('• 8 stamps = 1 free drink'), findsOneWidget);
    expect(find.text('• No daily limit'), findsOneWidget);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('owners stay out of the customer and staff areas', (
    tester,
  ) async {
    final router = await pumpRouter(tester, signedInOwner());
    for (final route in [Routes.customerHome, Routes.staffHome]) {
      router.go(route);
      await tester.pumpAndSettle();
      expect(find.byType(OwnerDashboardScreen), findsOneWidget);
    }
  });
}
