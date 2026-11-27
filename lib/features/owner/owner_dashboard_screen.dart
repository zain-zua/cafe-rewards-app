import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_page.dart';
import '../../models/ledger_entry.dart';
import '../../models/today_stats.dart';
import '../../providers/cafe_config_provider.dart';
import '../../providers/owner_providers.dart';

/// Owner's Dashboard: today's numbers, live, and the latest till activity.
class OwnerDashboardScreen extends ConsumerWidget {
  const OwnerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayStatsProvider);
    final customers = ref.watch(customerCountProvider);
    final colors = context.appColors;

    return AppPage(
      title: 'Today',
      children: switch (today) {
        AsyncData(:final value) => [
          _StatGrid(stats: value, customers: customers.value),
          const SizedBox(height: 24),
          Semantics(
            header: true,
            child: Text(
              'Latest at the till',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 12),
          if (value.latest.isEmpty)
            Text(
              'Nothing yet today. Stamps appear here as soon as the till '
              'gives them.',
              style: TextStyle(color: colors.inkMuted),
            )
          else
            _LatestList(entries: value.latest),
        ],
        AsyncError() => [
          Text(
            "Couldn't load today's numbers. Check the connection.",
            style: TextStyle(color: colors.inkMuted),
          ),
        ],
        _ => [const Center(child: CircularProgressIndicator())],
      },
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.stats, required this.customers});

  final TodayStats stats;

  /// Null while still loading.
  final int? customers;

  @override
  Widget build(BuildContext context) {
    final tiles = [
      _StatTile(
        value: '${stats.stampsGiven}',
        label: 'Stamps given',
        icon: Icons.local_cafe,
        highlight: true,
      ),
      _StatTile(
        value: '${stats.freeDrinksRedeemed}',
        label: 'Free drinks redeemed',
        icon: Icons.card_giftcard,
      ),
      _StatTile(
        value: '${stats.customersServed}',
        label: 'Customers served',
        icon: Icons.people_outline,
      ),
      _StatTile(
        value: customers == null ? '…' : '$customers',
        label: 'Customers signed up (all time)',
        icon: Icons.person_add_alt,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        // Two tiles a row on phones, four on a wide tablet or web.
        final perRow = constraints.maxWidth > 700 ? 4 : 2;
        const gap = 12.0;
        final width = (constraints.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final tile in tiles) SizedBox(width: width, child: tile),
          ],
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    required this.icon,
    this.highlight = false,
  });

  final String value;
  final String label;
  final IconData icon;

  /// The headline number, in the café's accent colour.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final foreground = highlight ? colors.cream : colors.ink;

    return Semantics(
      container: true,
      label: '$label: $value',
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 128),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: highlight ? colors.accent : colors.warmGrey,
            borderRadius: BorderRadius.circular(AppRadii.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: foreground),
              const SizedBox(height: 10),
              Text(
                value,
                style: Theme.of(
                  context,
                ).textTheme.headlineMedium?.copyWith(color: foreground),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: highlight ? colors.cream : colors.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LatestList extends ConsumerWidget {
  const _LatestList({required this.entries});

  final List<LedgerEntry> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(cafeConfigProvider).loyalty;
    final colors = context.appColors;

    String describe(LedgerEntry entry) {
      if (entry.type == 'redeem') {
        final drinks = -entry.quantity ~/ rules.stampsPerReward;
        return drinks == 1
            ? 'Free drink redeemed'
            : '$drinks free drinks redeemed';
      }
      return entry.quantity == 1
          ? '1 stamp given'
          : '${entry.quantity} stamps given';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        child: Column(
          children: [
            for (var i = 0; i < entries.length; i++) ...[
              if (i > 0) const Divider(),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Row(
                  children: [
                    Icon(
                      entries[i].type == 'redeem'
                          ? Icons.card_giftcard
                          : Icons.local_cafe_outlined,
                      color: colors.accent,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        describe(entries[i]),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      entries[i].createdAt == null
                          ? 'Syncing…'
                          : formatTime(entries[i].createdAt!),
                      style: TextStyle(color: colors.inkMuted),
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
