import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/formatting.dart';
import '../../../core/theme.dart';
import '../../../models/promo.dart';
import '../../../providers/promo_providers.dart';

/// "Offers for you" on Home: a sideways row of the café's live offers (as
/// in the design mockup). Shows nothing at all when there are none.
class OffersRow extends ConsumerWidget {
  const OffersRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offers = ref.watch(livePromosProvider);
    if (offers.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(
            'Offers for you',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final offer in offers)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: _OfferCard(offer: offer),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer});

  final Promo offer;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: 248,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.warmGrey,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // No photos on the free plan: a band in the café's colour.
          Container(
            height: 64,
            width: double.infinity,
            color: colors.accent,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Icon(Icons.local_offer, color: colors.cream),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  offer.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (offer.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    offer.description,
                    style: TextStyle(fontSize: 13, color: colors.inkMuted),
                  ),
                ],
                if (offer.endsOn != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Until ${formatDay(offer.endsOn!)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors.accent,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
