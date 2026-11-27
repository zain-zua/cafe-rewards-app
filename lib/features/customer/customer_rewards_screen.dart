import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cafe_config.dart';
import '../../core/formatting.dart';
import '../../core/theme.dart';
import '../../models/ledger_entry.dart';
import '../../providers/auth_providers.dart';
import '../../providers/cafe_config_provider.dart';
import '../../providers/loyalty_providers.dart';
import '../../core/widgets/app_page.dart';

/// Rewards tab: progress to the next free drink, any free drinks ready,
/// and recent stamps.
class CustomerRewardsScreen extends ConsumerWidget {
  const CustomerRewardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stampCount = ref.watch(
      authStateProvider.select((state) => state.value?.stampCount ?? 0),
    );
    final rules = ref.watch(cafeConfigProvider).loyalty;
    final history = ref.watch(myHistoryProvider);
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;

    final filled = rules.stampsTowardsNext(stampCount);
    final rewards = rules.rewardsAvailable(stampCount);
    final toGo = rules.stampsPerReward - filled;

    return AppPage(
      title: 'Rewards',
      children: [
        // Progress card.
        Container(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
          decoration: BoxDecoration(
            color: colors.accent,
            borderRadius: BorderRadius.circular(AppRadii.hero),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: colors.cream,
                    child: Icon(Icons.card_giftcard, color: colors.accent),
                  ),
                  const SizedBox(width: 14),
                  // Takes the rest of the row, so long text (or large
                  // accessibility text) wraps instead of overflowing.
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Free drink',
                          style: text.titleLarge?.copyWith(color: colors.cream),
                        ),
                        Text(
                          '$toGo more ${toGo == 1 ? 'stamp' : 'stamps'} to go',
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            color: colors.cream,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: filled / rules.stampsPerReward,
                  minHeight: 12,
                  color: colors.cream,
                  backgroundColor: colors.cream.withValues(alpha: 0.25),
                  semanticsLabel: '$filled of ${rules.stampsPerReward} stamps',
                ),
              ),
              const SizedBox(height: 8),
              DefaultTextStyle.merge(
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.cream,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('$filled ${filled == 1 ? 'stamp' : 'stamps'}'),
                    Text('${rules.stampsPerReward} stamps'),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Free drinks ready, or what happens when there will be.
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          decoration: BoxDecoration(
            color: rewards > 0 ? colors.creamLight : null,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(
              color: rewards > 0
                  ? colors.accent
                  : colors.ink.withValues(alpha: 0.25),
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                rewards > 0
                    ? (rewards == 1
                          ? '1 free drink ready'
                          : '$rewards free drinks ready')
                    : 'Nothing to redeem yet',
                style: text.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                rewards > 0
                    ? 'Show your code at the till and choose any drink.'
                    : 'When you reach ${rules.stampsPerReward} stamps, your '
                          'free drink will appear here.',
                style: TextStyle(color: colors.inkMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Semantics(
          header: true,
          child: Text('Recent activity', style: text.titleLarge),
        ),
        const SizedBox(height: 12),
        switch (history) {
          AsyncData(:final value) when value.isEmpty => Text(
            'No stamps yet. Show your code at the till to get your first.',
            style: TextStyle(color: colors.inkMuted),
          ),
          AsyncData(:final value) => _ActivityList(
            entries: value,
            rules: rules,
          ),
          AsyncError() => Text(
            "Couldn't load your activity right now.",
            style: TextStyle(color: colors.inkMuted),
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ],
    );
  }
}

class _ActivityList extends StatelessWidget {
  const _ActivityList({required this.entries, required this.rules});

  final List<LedgerEntry> entries;
  final LoyaltyRules rules;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        child: Column(
          children: [
            for (var i = 0; i < entries.length; i++) ...[
              if (i > 0) const Divider(),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _describe(entries[i], rules),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            entries[i].createdAt == null
                                ? 'Just now'
                                : formatDateTime(entries[i].createdAt!),
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      _signed(entries[i].quantity),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colors.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// "Stamp added", "3 stamps added" or "Free drink redeemed".
String _describe(LedgerEntry entry, LoyaltyRules rules) {
  if (entry.type == 'redeem') {
    final drinks = -entry.quantity ~/ rules.stampsPerReward;
    return drinks == 1 ? 'Free drink redeemed' : '$drinks free drinks redeemed';
  }
  return entry.quantity == 1 ? 'Stamp added' : '${entry.quantity} stamps added';
}

/// "+2" or "−8" (a real minus sign, which screen readers say as "minus").
String _signed(int quantity) => quantity < 0 ? '−${-quantity}' : '+$quantity';
