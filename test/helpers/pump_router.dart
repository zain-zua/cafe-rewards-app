import 'package:cafe_loyalty_app/core/cafe_config.dart';
import 'package:cafe_loyalty_app/core/theme.dart';
import 'package:cafe_loyalty_app/features/staff/widgets/camera_view.dart';
import 'package:cafe_loyalty_app/providers/auth_providers.dart';
import 'package:cafe_loyalty_app/providers/cafe_config_provider.dart';
import 'package:cafe_loyalty_app/providers/loyalty_providers.dart';
import 'package:cafe_loyalty_app/providers/menu_providers.dart';
import 'package:cafe_loyalty_app/providers/owner_providers.dart';
import 'package:cafe_loyalty_app/providers/privacy_providers.dart';
import 'package:cafe_loyalty_app/providers/promo_providers.dart';
import 'package:cafe_loyalty_app/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_loyalty_repository.dart';
import '../fakes/fake_menu_repository.dart';
import '../fakes/fake_owner_repository.dart';
import '../fakes/fake_privacy_repository.dart';
import '../fakes/fake_promo_repository.dart';

/// Starts the app's real router and theme with fake repositories, on a
/// phone-sized screen (390x844, as in the design mockup). Returns the
/// router so a test can navigate with `router.go(...)`.
Future<GoRouter> pumpRouter(
  WidgetTester tester,
  FakeAuthRepository fake, {
  FakeLoyaltyRepository? loyalty,
  FakeOwnerRepository? owner,
  FakeMenuRepository? menu,
  FakePromoRepository? promos,
  FakePrivacyRepository? privacy,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(fake),
      cafeConfigProvider.overrideWithValue(demoCafeConfig),
      loyaltyRepositoryProvider.overrideWithValue(
        loyalty ?? FakeLoyaltyRepository(),
      ),
      privacyRepositoryProvider.overrideWithValue(
        privacy ?? FakePrivacyRepository(),
      ),
      promoRepositoryProvider.overrideWithValue(
        promos ?? FakePromoRepository(),
      ),
      menuRepositoryProvider.overrideWithValue(menu ?? FakeMenuRepository()),
      ownerRepositoryProvider.overrideWithValue(owner ?? FakeOwnerRepository()),
      // The real camera needs a device; staff screens get a blank one.
      cameraViewProvider.overrideWithValue(
        (context, onScanned) => const SizedBox(),
      ),
    ],
  );
  addTearDown(container.dispose);
  // listen, not read: Riverpod 3 pauses providers nobody listens to, and
  // a paused router would miss auth changes. The app does the same with
  // `ref.watch(routerProvider)` in app.dart.
  final router = container.listen(routerProvider, (_, _) {}).read();

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: appTheme(demoCafeConfig),
        routerConfig: router,
      ),
    ),
  );
  if (fake.stillLoading) {
    // The splash spinner never stops, so "wait until settled" would time
    // out; just draw a couple of frames instead.
    await tester.pump();
    await tester.pump();
  } else {
    await tester.pumpAndSettle();
  }
  return router;
}
