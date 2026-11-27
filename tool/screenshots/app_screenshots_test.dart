// Renders the app's real screens with made-up demo data into PNG files,
// for store listings, pitches and posts. It's not part of the test suite:
// it lives outside test/, so `flutter test` and CI don't run it.
//
//   flutter test tool/screenshots/app_screenshots_test.dart
//
// Images go to build/screenshots/ at 1170 x 2532 (a 390 x 844 phone at 3x).
// No Firebase: the screens get the same fake repositories as the tests,
// filled with demo data, and the café's real fonts and icons are loaded so
// text renders as it does on a phone.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cafe_loyalty_app/core/allergens.dart';
import 'package:cafe_loyalty_app/core/cafe_config.dart';
import 'package:cafe_loyalty_app/core/constants.dart';
import 'package:cafe_loyalty_app/core/theme.dart';
import 'package:cafe_loyalty_app/features/staff/widgets/camera_view.dart';
import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:cafe_loyalty_app/models/customer_card.dart';
import 'package:cafe_loyalty_app/models/ledger_entry.dart';
import 'package:cafe_loyalty_app/models/menu.dart';
import 'package:cafe_loyalty_app/models/promo.dart';
import 'package:cafe_loyalty_app/models/today_stats.dart';
import 'package:cafe_loyalty_app/providers/auth_providers.dart';
import 'package:cafe_loyalty_app/providers/cafe_config_provider.dart';
import 'package:cafe_loyalty_app/providers/loyalty_providers.dart';
import 'package:cafe_loyalty_app/providers/menu_providers.dart';
import 'package:cafe_loyalty_app/providers/owner_providers.dart';
import 'package:cafe_loyalty_app/providers/privacy_providers.dart';
import 'package:cafe_loyalty_app/providers/promo_providers.dart';
import 'package:cafe_loyalty_app/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../test/fakes/fake_auth_repository.dart';
import '../../test/fakes/fake_loyalty_repository.dart';
import '../../test/fakes/fake_menu_repository.dart';
import '../../test/fakes/fake_owner_repository.dart';
import '../../test/fakes/fake_privacy_repository.dart';
import '../../test/fakes/fake_promo_repository.dart';

const _outDir = 'build/screenshots';
final _shotKey = GlobalKey();

// ---------- demo data ----------

const _samCode = 'K7QM3XRA';

const _sam = AppUser(
  uid: 'sam',
  email: 'sam@example.com',
  name: 'Sam',
  role: UserRole.customer,
  stampCount: 5,
  marketingOptIn: false,
  emailVerified: true,
  customerCode: _samCode,
);

AppUser _staffOrOwner(UserRole role) => AppUser(
  uid: role.name,
  email: '${role.name}@example.com',
  name: role == UserRole.owner ? 'Alex' : 'Till',
  role: role,
  stampCount: 0,
  marketingOptIn: false,
  emailVerified: true,
);

const _menu = Menu(
  categories: [
    MenuCategory(id: 'hot', name: 'Hot drinks', sortOrder: 1),
    MenuCategory(id: 'cold', name: 'Cold drinks', sortOrder: 2),
    MenuCategory(id: 'food', name: 'Food', sortOrder: 3),
  ],
  items: [
    MenuItem(
      id: 'espresso',
      name: 'Espresso',
      description: 'A double shot of our house blend',
      pricePence: 220,
      categoryId: 'hot',
      sortOrder: 1,
    ),
    MenuItem(
      id: 'americano',
      name: 'Americano',
      description: 'Espresso topped up with hot water',
      pricePence: 260,
      categoryId: 'hot',
      sortOrder: 2,
    ),
    MenuItem(
      id: 'latte',
      name: 'Latte',
      description: 'Double shot with steamed milk',
      pricePence: 320,
      categoryId: 'hot',
      sortOrder: 3,
      allergens: {Allergen.milk},
    ),
    MenuItem(
      id: 'flat-white',
      name: 'Flat white',
      description: 'Strong and smooth, with a thin layer of milk',
      pricePence: 310,
      categoryId: 'hot',
      sortOrder: 4,
      allergens: {Allergen.milk},
    ),
    MenuItem(
      id: 'pumpkin',
      name: 'Pumpkin latte',
      description: 'Back for autumn',
      pricePence: 360,
      categoryId: 'hot',
      sortOrder: 5,
      available: false,
      allergens: {Allergen.milk},
    ),
    MenuItem(
      id: 'iced-latte',
      name: 'Iced latte',
      description: 'Double shot over ice with cold milk',
      pricePence: 350,
      categoryId: 'cold',
      sortOrder: 1,
      allergens: {Allergen.milk},
    ),
    MenuItem(
      id: 'croissant',
      name: 'Almond croissant',
      description: 'Baked fresh every morning',
      pricePence: 290,
      categoryId: 'food',
      sortOrder: 1,
      allergens: {Allergen.gluten, Allergen.nuts, Allergen.milk, Allergen.eggs},
    ),
    MenuItem(
      id: 'banana-bread',
      name: 'Banana bread',
      description: 'A thick slice, lightly toasted',
      pricePence: 270,
      categoryId: 'food',
      sortOrder: 2,
      allergens: {Allergen.gluten, Allergen.eggs, Allergen.milk},
    ),
  ],
);

const _promos = [
  Promo(
    id: 'lattes',
    title: '2-for-1 lattes before 10am',
    description: 'Bring a friend, Monday to Friday.',
    endsOn: '2026-12-24',
  ),
  Promo(
    id: 'cookie',
    title: 'Free cookie with any hot drink',
    description: 'Every weekend, while they last.',
  ),
  Promo(
    id: 'students',
    title: 'Student Tuesdays',
    description: '10% off any drink with a student card.',
    active: false,
  ),
];

final _history = [
  LedgerEntry(
    id: 'h1',
    type: 'stamp',
    quantity: 2,
    createdAt: DateTime(2026, 11, 25, 8, 41),
  ),
  LedgerEntry(
    id: 'h2',
    type: 'stamp',
    quantity: 1,
    createdAt: DateTime(2026, 11, 22, 12, 15),
  ),
  LedgerEntry(
    id: 'h3',
    type: 'redeem',
    quantity: -8,
    createdAt: DateTime(2026, 11, 20, 9, 2),
  ),
  LedgerEntry(
    id: 'h4',
    type: 'stamp',
    quantity: 2,
    createdAt: DateTime(2026, 11, 18, 16, 30),
  ),
];

final _today = TodayStats(
  day: '2026-11-27',
  stampsGiven: 42,
  freeDrinksRedeemed: 3,
  customersServed: 17,
  latest: [
    LedgerEntry(
      id: 't1',
      type: 'redeem',
      quantity: -16,
      createdAt: DateTime(2026, 11, 27, 14, 10),
    ),
    LedgerEntry(
      id: 't2',
      type: 'stamp',
      quantity: 2,
      createdAt: DateTime(2026, 11, 27, 14, 5),
    ),
    LedgerEntry(
      id: 't3',
      type: 'stamp',
      quantity: 1,
      createdAt: DateTime(2026, 11, 27, 13, 52),
    ),
    LedgerEntry(
      id: 't4',
      type: 'stamp',
      quantity: 3,
      createdAt: DateTime(2026, 11, 27, 13, 40),
    ),
  ],
);

// A customer at the till with 19 stamps: 2 free drinks ready, 3 towards the next.
const _atTill = CustomerCard(
  uid: 'priya',
  name: 'Priya',
  stampCount: 19,
  stampsToday: 1,
);

// ---------- rendering ----------

/// Loads the fonts a phone would have, so text and icons render properly
/// (tests otherwise draw every letter as a box).
Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final path in paths) {
      final bytes = File(path).readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? 'C:/flutter';
  final material = '$flutterRoot/bin/cache/artifacts/material_fonts';
  await load('Fraunces', [
    'assets/fonts/Fraunces-SemiBold.ttf',
    'assets/fonts/Fraunces-Bold.ttf',
  ]);
  await load('DM Sans', [
    'assets/fonts/DMSans-Regular.ttf',
    'assets/fonts/DMSans-Medium.ttf',
    'assets/fonts/DMSans-Bold.ttf',
  ]);
  await load('MaterialIcons', ['$material/materialicons-regular.otf']);
  await load('Roboto', [
    '$material/roboto-regular.ttf',
    '$material/roboto-medium.ttf',
    '$material/roboto-bold.ttf',
  ]);
}

/// A stand-in for the till's camera: a dark viewfinder with a QR frame.
Widget _fakeCamera(BuildContext context, ValueChanged<String> onScanned) {
  return DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF3A3F33), Color(0xFF15180F)],
      ),
    ),
    child: Center(
      child: Container(
        width: 170,
        height: 170,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.white, width: 3),
          borderRadius: BorderRadius.circular(24),
        ),
      ),
    ),
  );
}

/// Starts the real app (router, theme, screens) for [user] with demo data.
Future<GoRouter> _pumpApp(
  WidgetTester tester, {
  AppUser? user,
  FakeLoyaltyRepository? loyalty,
}) async {
  // A 390 x 844 phone with a status bar and home indicator.
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
  tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository(signedInAs: user),
      ),
      cafeConfigProvider.overrideWithValue(demoCafeConfig),
      loyaltyRepositoryProvider.overrideWithValue(
        loyalty ?? (FakeLoyaltyRepository()..history = _history),
      ),
      privacyRepositoryProvider.overrideWithValue(FakePrivacyRepository()),
      promoRepositoryProvider.overrideWithValue(FakePromoRepository(_promos)),
      menuRepositoryProvider.overrideWithValue(FakeMenuRepository(_menu)),
      ownerRepositoryProvider.overrideWithValue(
        FakeOwnerRepository(today: _today, customers: 250),
      ),
      cameraViewProvider.overrideWithValue(_fakeCamera),
    ],
  );
  addTearDown(container.dispose);
  final router = container.listen(routerProvider, (_, _) {}).read();

  await tester.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: appTheme(demoCafeConfig),
          routerConfig: router,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Future<void> _go(WidgetTester tester, GoRouter router, String route) async {
  router.go(route);
  await tester.pumpAndSettle();
}

/// Saves what's on screen as build/screenshots/[name].png at 3x.
Future<void> _shoot(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_shotKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 3);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_outDir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

/// A test that draws real shadows (tests turn them off by default). The
/// setting is put back before the test ends, as the framework checks.
void _screens(String description, WidgetTesterCallback body) {
  testWidgets(description, (tester) async {
    debugDisableShadows = false;
    try {
      await body(tester);
      // Close the app and let any timers it started (e.g. the till's
      // "back to the scanner") run out, as the framework checks.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
    } finally {
      debugDisableShadows = true;
    }
  });
}

void main() {
  setUpAll(_loadFonts);

  _screens('customer screens', (tester) async {
    var router = await _pumpApp(tester);
    await _go(tester, router, Routes.signUp);
    await _shoot(tester, '01-sign-up');

    router = await _pumpApp(tester, user: _sam);
    await _go(tester, router, Routes.customerHome);
    await _shoot(tester, '02-customer-home');
    await _go(tester, router, Routes.customerCode);
    await _shoot(tester, '03-customer-code');
    await _go(tester, router, Routes.customerMenu);
    await _shoot(tester, '04-customer-menu');
    await _go(tester, router, Routes.customerRewards);
    await _shoot(tester, '05-customer-rewards');
    await _go(tester, router, Routes.customerProfile);
    await _shoot(tester, '06-customer-profile');
  });

  _screens('till screens', (tester) async {
    final loyalty = FakeLoyaltyRepository({_samCode: _atTill});
    await _pumpApp(
      tester,
      user: _staffOrOwner(UserRole.staff),
      loyalty: loyalty,
    );
    await _shoot(tester, '07-till-scan');

    // Staff type the code (as if scanned) and look the customer up.
    await tester.enterText(find.byType(TextField), 'K7QM-3XRA');
    await tester.tap(find.text('Find'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('One more'));
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await _shoot(tester, '08-till-customer');

    await tester.tap(find.text('Add 2 stamps'));
    await tester.pumpAndSettle();
    await _shoot(tester, '09-till-done');
    // Let the done screen's "back to the scanner" timer finish.
    await tester.pump(const Duration(minutes: 1));
  });

  _screens('owner screens', (tester) async {
    final router = await _pumpApp(tester, user: _staffOrOwner(UserRole.owner));
    await _go(tester, router, Routes.ownerHome);
    await _shoot(tester, '10-owner-today');
    await _go(tester, router, Routes.ownerMenu);
    await _shoot(tester, '11-owner-menu');
    await _go(tester, router, Routes.ownerOffers);
    await _shoot(tester, '12-owner-offers');
  });
}
