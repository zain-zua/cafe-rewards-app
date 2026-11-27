import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../providers/auth_providers.dart';
import '../../providers/cafe_config_provider.dart';
import '../../core/widgets/app_page.dart';
import 'widgets/offers_row.dart';
import 'widgets/stamp_card.dart';

/// Home tab: greeting, the stamp card, "Show my code" and the café's
/// live offers.
class CustomerHomeScreen extends ConsumerWidget {
  const CustomerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value;
    final cafe = ref.watch(cafeConfigProvider);
    final name = user?.name ?? '';

    return AppPage(
      title: name.isEmpty ? 'Hello!' : 'Hi, $name',
      children: [
        StampCard(stampCount: user?.stampCount ?? 0, rules: cafe.loyalty),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: () => context.push(Routes.customerCode),
          icon: const Icon(Icons.qr_code_2),
          label: const Text('Show my code'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        ),
        const OffersRow(),
      ],
    );
  }
}
