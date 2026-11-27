import 'package:flutter/material.dart';

import '../../../core/cafe_config.dart';
import '../../../core/theme.dart';

/// The "hero" stamp card on Home, in the café's accent colour: one circle per stamp towards the
/// next free drink, the last circle a gift. Numbers come from the café's
/// [LoyaltyRules], never hardcoded.
class StampCard extends StatelessWidget {
  const StampCard({required this.stampCount, required this.rules, super.key});

  final int stampCount;
  final LoyaltyRules rules;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final filled = rules.stampsTowardsNext(stampCount);
    final rewards = rules.rewardsAvailable(stampCount);
    final toGo = rules.stampsPerReward - filled;

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
      decoration: BoxDecoration(
        color: colors.accent,
        borderRadius: BorderRadius.circular(AppRadii.hero),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  'YOUR STAMP CARD',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: colors.cream,
                  ),
                ),
              ),
              Text(
                '$filled / ${rules.stampsPerReward}',
                style: text.headlineSmall?.copyWith(color: colors.cream),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // Read out as one sentence by screen readers, instead of
          // "circle, circle, circle...".
          Semantics(
            container: true,
            label: '$filled of ${rules.stampsPerReward} stamps',
            child: ExcludeSemantics(
              child: GridView.count(
                crossAxisCount: 4,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (var i = 0; i < rules.stampsPerReward; i++)
                    _StampDot(
                      filled: i < filled,
                      isGift: i == rules.stampsPerReward - 1,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            rewards > 0
                ? 'You have $rewards free ${rewards == 1 ? 'drink' : 'drinks'}! '
                      'Show your code at the till.'
                : '$toGo more ${toGo == 1 ? 'stamp' : 'stamps'} until your '
                      'free drink',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: colors.cream,
            ),
          ),
        ],
      ),
    );
  }
}

class _StampDot extends StatelessWidget {
  const _StampDot({required this.filled, required this.isGift});

  final bool filled;

  /// The last circle: the free drink.
  final bool isGift;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final icon = isGift ? Icons.card_giftcard : Icons.check;

    if (filled) {
      return DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: colors.cream),
        child: Icon(icon, size: 24, color: colors.accent),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: colors.cream.withValues(alpha: isGift ? 0.9 : 0.4),
          width: 2,
        ),
      ),
      child: isGift ? Icon(icon, size: 24, color: colors.cream) : null,
    );
  }
}
