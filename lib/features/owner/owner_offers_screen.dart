import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/formatting.dart';
import '../../core/theme.dart';
import '../../core/uk_day.dart';
import '../../core/widgets/app_page.dart';
import '../../models/promo.dart';
import '../../providers/promo_providers.dart';

/// Owner's Offers tab: every offer with a show/hide switch and its end
/// date; tap one to edit. Live offers appear on customers' Home.
class OwnerOffersScreen extends ConsumerWidget {
  const OwnerOffersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promos = ref.watch(promosProvider);
    final colors = context.appColors;

    return AppPage(
      title: 'Offers',
      children: switch (promos) {
        AsyncData(:final value) => [
          FilledButton.icon(
            onPressed: () => context.push(Routes.ownerOfferNew),
            icon: const Icon(Icons.add),
            label: const Text('Add offer'),
          ),
          const SizedBox(height: 8),
          Text(
            'Offers that are switched on show on customers\' Home screen '
            'until their end date.',
            style: TextStyle(color: colors.inkMuted),
          ),
          const SizedBox(height: 20),
          if (value.isEmpty)
            Text('No offers yet.', style: TextStyle(color: colors.inkMuted))
          else
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < value.length; i++) ...[
                    if (i > 0) const Divider(),
                    _OfferRow(promo: value[i]),
                  ],
                ],
              ),
            ),
        ],
        AsyncError() => [
          Text(
            "Couldn't load offers. Check the connection.",
            style: TextStyle(color: colors.inkMuted),
          ),
        ],
        _ => [const Center(child: CircularProgressIndicator())],
      },
    );
  }
}

class _OfferRow extends ConsumerWidget {
  const _OfferRow({required this.promo});

  final Promo promo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final today = ukDay(DateTime.now());
    final live = promo.isLiveOn(today);
    final status = promo.hasEndedBy(today)
        ? 'Ended ${formatDay(promo.endsOn!)}'
        : !promo.active
        ? 'Hidden'
        : promo.endsOn == null
        ? 'Showing'
        : 'Showing until ${formatDay(promo.endsOn!)}';

    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(18, 4, 8, 4),
      title: Text(
        promo.title,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: live ? colors.ink : colors.inkMuted,
        ),
      ),
      subtitle: Text(status, style: TextStyle(color: colors.inkMuted)),
      onTap: () => context.push('${Routes.ownerOfferItem}/${promo.id}'),
      trailing: Switch(
        value: promo.active,
        onChanged: (on) async {
          final result = await ref
              .read(promoRepositoryProvider)
              .savePromo(promo.copyWith(active: on));
          if (!context.mounted) return;
          result.fold(
            onSuccess: (_) {},
            onFailure: (error) => ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(error.message))),
          );
        },
      ),
    );
  }
}
