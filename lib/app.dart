import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/cafe_config.dart';
import 'core/theme.dart';
import 'router.dart';

/// Root widget. Takes the deployment's [CafeConfig] as a constructor
/// argument (passed in from `main_dev.dart`/`main_prod.dart`) rather than
/// importing `demoCafeConfig` directly — swapping to a different
/// white-label client means changing the entrypoint, never this file.
class CafeLoyaltyApp extends ConsumerWidget {
  const CafeLoyaltyApp({required this.cafeConfig, super.key});

  final CafeConfig cafeConfig;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: cafeConfig.displayName,
      theme: appTheme(cafeConfig),
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
