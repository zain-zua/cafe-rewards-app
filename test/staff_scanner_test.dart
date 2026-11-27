// Tests for the till: scan or type a code, pick drinks, add stamps.

import 'package:cafe_loyalty_app/core/cafe_config.dart';
import 'package:cafe_loyalty_app/core/customer_code.dart';
import 'package:cafe_loyalty_app/core/theme.dart';
import 'package:cafe_loyalty_app/features/staff/staff_home_screen.dart';
import 'package:cafe_loyalty_app/features/staff/widgets/camera_view.dart';
import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:cafe_loyalty_app/models/customer_card.dart';
import 'package:cafe_loyalty_app/providers/auth_providers.dart';
import 'package:cafe_loyalty_app/providers/cafe_config_provider.dart';
import 'package:cafe_loyalty_app/providers/loyalty_providers.dart';
import 'package:cafe_loyalty_app/providers/till_sync_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_loyalty_repository.dart';

const aliceCode = 'K7QM3XRA';

CustomerCard alice({int stamps = 3, int today = 1}) => CustomerCard(
  uid: 'alice',
  name: 'Alice',
  stampCount: stamps,
  stampsToday: today,
);

/// A fake camera: tapping "Fake scan" reports [qrData] as if seen.
CameraViewBuilder fakeCamera(String qrData) =>
    (context, onScanned) => Center(
      child: TextButton(
        onPressed: () => onScanned(qrData),
        child: const Text('Fake scan'),
      ),
    );

/// The demo café, but with a daily limit of 5 (the demo has none).
const cafeWithDailyCap = CafeConfig(
  cafeId: 'capped',
  displayName: 'Capped Café',
  colors: CafePalette(
    cream: Color(0xFFF5EFE0),
    creamLight: Color(0xFFFFFDF7),
    ink: Color(0xFF1E1B18),
    accent: Color(0xFF6B1E2E),
    warmGrey: Color(0xFFEDE7D9),
    inkMuted: Color(0xFF625C54),
  ),
  logoAssetPath: '',
  loyalty: LoyaltyRules(dailyStampCap: 5),
  legal: CafeLegal(
    businessName: 'Capped Ltd',
    address: '-',
    privacyEmail: 'p@x.com',
  ),
);

Future<FakeLoyaltyRepository> pumpTill(
  WidgetTester tester, {
  CustomerCard? customer,
  CafeConfig cafe = demoCafeConfig,
  bool offline = false,
  String qrData = 'cafeloyalty:$aliceCode',
}) async {
  final loyalty = FakeLoyaltyRepository({aliceCode: customer ?? alice()})
    ..offline = offline;
  // A till tablet in portrait (the default test screen is 800x600).
  tester.view.physicalSize = const Size(800, 1280);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedInAs: testUser(UserRole.staff)),
        ),
        cafeConfigProvider.overrideWithValue(cafe),
        loyaltyRepositoryProvider.overrideWithValue(loyalty),
        cameraViewProvider.overrideWithValue(fakeCamera(qrData)),
      ],
      child: MaterialApp(theme: appTheme(cafe), home: const StaffHomeScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return loyalty;
}

Future<void> scan(WidgetTester tester) async {
  await tester.tap(find.text('Fake scan'));
  await tester.pumpAndSettle();
}

Future<void> typeCode(WidgetTester tester, String code) async {
  await tester.enterText(find.widgetWithText(TextField, 'Code'), code);
  await tester.tap(find.text('Find'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('scan → card → 3 drinks → stamps added → next customer', (
    tester,
  ) async {
    final loyalty = await pumpTill(tester);

    await scan(tester);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('3 / 8 stamps'), findsOneWidget);
    expect(find.text('Today: 1'), findsOneWidget); // no daily limit

    // A redraw between taps, as on a real screen.
    await tester.tap(find.byTooltip('One more'));
    await tester.pump();
    await tester.tap(find.byTooltip('One more'));
    await tester.pump();
    await tester.tap(find.text('Add 3 stamps'));
    await tester.pumpAndSettle();

    expect(loyalty.issued, [('alice', 3)]);
    expect(find.text('3 stamps added'), findsOneWidget);
    expect(find.text('Alice now has 6 / 8.'), findsOneWidget);

    await tester.tap(find.text('Next customer'));
    await tester.pumpAndSettle();
    expect(find.text('Fake scan'), findsOneWidget);
  });

  testWidgets('reaching 8 says a free drink is ready', (tester) async {
    await pumpTill(tester, customer: alice(stamps: 7, today: 0));

    await scan(tester);
    await tester.tap(find.text('Add 1 stamp'));
    await tester.pumpAndSettle();

    expect(find.text('Alice now has 0 / 8.'), findsOneWidget);
    expect(find.text('They have a free drink ready!'), findsOneWidget);
  });

  testWidgets('a QR that is not a loyalty code is ignored with a message', (
    tester,
  ) async {
    await pumpTill(tester, qrData: 'https://example.com/menu');

    await scan(tester);

    expect(find.text("That QR code isn't a loyalty code."), findsOneWidget);
  });

  testWidgets('typed code: dashes and lower case are fine', (tester) async {
    await pumpTill(tester);

    await typeCode(tester, 'k7qm-3xra');

    expect(find.text('Alice'), findsOneWidget);
  });

  testWidgets('typed nonsense explains the code format', (tester) async {
    await pumpTill(tester);

    await typeCode(tester, 'hello');

    expect(
      find.text('Codes are 8 letters and numbers, like K7QM-3XRA.'),
      findsOneWidget,
    );
  });

  testWidgets('unknown code', (tester) async {
    await pumpTill(tester);

    await typeCode(tester, CustomerCode.format('ZZZZ2222'));

    expect(find.text('No customer has that code.'), findsOneWidget);
  });

  testWidgets('no daily limit: 12 already today, still up to 5 a scan', (
    tester,
  ) async {
    await pumpTill(tester, customer: alice(today: 12));

    await scan(tester);

    expect(find.text('Today: 12'), findsOneWidget);
    expect(find.textContaining('more today'), findsNothing);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byTooltip('One more'));
      await tester.pump();
    }
    expect(find.text('Add 5 stamps'), findsOneWidget);
  });

  testWidgets('with a daily limit: only what is left can be chosen', (
    tester,
  ) async {
    await pumpTill(tester, customer: alice(today: 4), cafe: cafeWithDailyCap);

    await scan(tester);

    expect(find.text('Up to 1 more today.'), findsOneWidget);
    final more = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.add),
    );
    expect(more.onPressed, isNull);
  });

  testWidgets('with a daily limit reached: no Add button', (tester) async {
    await pumpTill(tester, customer: alice(today: 5), cafe: cafeWithDailyCap);

    await scan(tester);

    expect(
      find.text('Daily limit reached. No more stamps today.'),
      findsOneWidget,
    );
    expect(find.textContaining('Add '), findsNothing);
  });

  testWidgets('a failed save shows why and keeps the customer', (tester) async {
    final loyalty = await pumpTill(tester);
    loyalty.failNextIssueWith = 'No connection. Check the wifi and try again.';

    await scan(tester);
    await tester.tap(find.text('Add 1 stamp'));
    await tester.pumpAndSettle();

    expect(
      find.text('No connection. Check the wifi and try again.'),
      findsOneWidget,
    );
    expect(find.text('Alice'), findsOneWidget);
  });

  group('free drinks', () {
    testWidgets('no banner below 8 stamps', (tester) async {
      await pumpTill(tester);
      await scan(tester);
      expect(find.textContaining('free drink'), findsNothing);
    });

    testWidgets('shows how many; redeem asks first, then updates the card', (
      tester,
    ) async {
      final loyalty = await pumpTill(tester, customer: alice(stamps: 19));
      await scan(tester);
      expect(find.text('2 free drinks ready'), findsOneWidget);
      expect(find.text('3 / 8 stamps'), findsOneWidget);

      await tester.tap(find.text('Redeem 1 free drink'));
      await tester.pumpAndSettle();
      expect(find.text('Redeem 1 free drink for Alice?'), findsOneWidget);
      await tester.tap(find.text('Redeem'));
      await tester.pumpAndSettle();

      expect(loyalty.redeemed, [('alice', 1)]);
      expect(find.text('Free drink redeemed.'), findsOneWidget);
      expect(find.text('1 free drink ready'), findsOneWidget);
      expect(find.text('3 / 8 stamps'), findsOneWidget); // leftovers kept
      // Still on her card, so paid drinks can be stamped too.
      expect(find.text('Add 1 stamp'), findsOneWidget);
    });

    testWidgets('redeem 2 at once: 16 stamps off, leftovers kept', (
      tester,
    ) async {
      final loyalty = await pumpTill(tester, customer: alice(stamps: 19));
      await scan(tester);

      await tester.tap(find.byTooltip('One more free drink'));
      await tester.pump();
      expect(find.text('Redeem 2 free drinks'), findsOneWidget);
      // Only 2 free drinks, so no going higher.
      final more = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.add).first,
      );
      expect(more.onPressed, isNull);

      await tester.tap(find.text('Redeem 2 free drinks'));
      await tester.pumpAndSettle();
      expect(find.text('Redeem 2 free drinks for Alice?'), findsOneWidget);
      await tester.tap(find.text('Redeem'));
      await tester.pumpAndSettle();

      expect(loyalty.redeemed, [('alice', 2)]);
      expect(find.text('2 free drinks redeemed.'), findsOneWidget);
      expect(find.textContaining('free drink ready'), findsNothing);
      expect(find.text('3 / 8 stamps'), findsOneWidget);
    });

    testWidgets('one free drink: no picker', (tester) async {
      await pumpTill(tester, customer: alice(stamps: 9));
      await scan(tester);

      expect(find.byTooltip('One more free drink'), findsNothing);
      expect(find.text('Redeem 1 free drink'), findsOneWidget);
    });

    testWidgets('"Not now" redeems nothing', (tester) async {
      final loyalty = await pumpTill(tester, customer: alice(stamps: 8));
      await scan(tester);

      await tester.tap(find.text('Redeem 1 free drink'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      expect(loyalty.redeemed, isEmpty);
      expect(find.text('1 free drink ready'), findsOneWidget);
    });

    testWidgets('just reached 8: redeem straight from "stamps added"', (
      tester,
    ) async {
      final loyalty = await pumpTill(tester, customer: alice(stamps: 7));
      await scan(tester);
      await tester.tap(find.text('Add 1 stamp'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Redeem a free drink'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Redeem 1 free drink'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Redeem'));
      await tester.pumpAndSettle();

      expect(loyalty.redeemed, [('alice', 1)]);
      expect(find.text('0 / 8 stamps'), findsOneWidget);
      expect(find.textContaining('free drink ready'), findsNothing);
    });
  });

  group('offline', () {
    testWidgets('shows an offline notice; stamps say they will sync', (
      tester,
    ) async {
      final loyalty = await pumpTill(tester, offline: true);
      expect(find.textContaining('Offline. Stamps are saved'), findsOneWidget);

      await scan(tester);
      await tester.tap(find.text('Add 1 stamp'));
      await tester.pumpAndSettle();

      expect(loyalty.issued, [('alice', 1)]);
      expect(find.text('1 stamp added'), findsOneWidget);
      expect(find.text('Alice now has 4 / 8.'), findsOneWidget);
      expect(
        find.text('Saved on this tablet. It will sync when the wifi is back.'),
        findsOneWidget,
      );
    });

    testWidgets('online: no notice, no "will sync"', (tester) async {
      await pumpTill(tester);
      expect(find.textContaining('Offline'), findsNothing);

      await scan(tester);
      await tester.tap(find.text('Add 1 stamp'));
      await tester.pumpAndSettle();
      expect(find.textContaining('will sync'), findsNothing);
    });

    testWidgets('redeeming offline says it will sync', (tester) async {
      await pumpTill(tester, customer: alice(stamps: 8), offline: true);
      await scan(tester);

      await tester.tap(find.text('Redeem 1 free drink'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Redeem'));
      await tester.pumpAndSettle();

      expect(
        find.text('Free drink redeemed (saved on this tablet, will sync).'),
        findsOneWidget,
      );
    });

    testWidgets('waiting count, and refused syncs until "Got it"', (
      tester,
    ) async {
      await pumpTill(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(StaffHomeScreen)),
      );
      final sync = container.read(tillSyncProvider.notifier);

      sync.queued();
      sync.queued();
      await tester.pump();
      expect(find.text('2 waiting to sync.'), findsOneWidget);

      sync.synced();
      sync.refused('A free drink redeemed while offline was not accepted.');
      await tester.pump();
      expect(find.textContaining('waiting to sync'), findsNothing);
      expect(
        find.text('A free drink redeemed while offline was not accepted.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Got it'));
      await tester.pump();
      expect(find.textContaining('not accepted'), findsNothing);
    });
  });
}
