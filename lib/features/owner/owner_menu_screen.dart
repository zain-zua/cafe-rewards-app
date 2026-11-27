import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/formatting.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_page.dart';
import '../../models/menu.dart';
import '../../providers/cafe_config_provider.dart';
import '../../providers/menu_providers.dart';
import 'widgets/categories_sheet.dart';

/// Owner's Menu tab: every item by category, with a quick show/hide
/// switch; tap an item to edit it. What's shown here (minus hidden items)
/// is what customers see on their Menu tab.
class OwnerMenuScreen extends ConsumerWidget {
  const OwnerMenuScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final menu = ref.watch(menuProvider);
    final colors = context.appColors;

    return AppPage(
      title: 'Menu',
      children: switch (menu) {
        AsyncData(:final value) => [
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: value.categories.isEmpty
                      ? null
                      : () => context.push(Routes.ownerMenuNewItem),
                  icon: const Icon(Icons.add),
                  label: const Text('Add item'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => showCategoriesSheet(context),
                  icon: const Icon(Icons.reorder),
                  label: const Text('Categories'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (value.categories.isEmpty)
            Text(
              'Start with a category, such as "Hot drinks", then add items '
              'to it.',
              style: TextStyle(color: colors.inkMuted),
            )
          else
            for (final category in value.categories)
              _CategorySection(category: category, menu: value),
        ],
        AsyncError() => [
          Text(
            "Couldn't load the menu. Check the connection.",
            style: TextStyle(color: colors.inkMuted),
          ),
        ],
        _ => [const Center(child: CircularProgressIndicator())],
      },
    );
  }
}

class _CategorySection extends ConsumerWidget {
  const _CategorySection({required this.category, required this.menu});

  final MenuCategory category;
  final Menu menu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final items = menu.itemsIn(category.id, all: true);

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    category.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => context.push(
                  '${Routes.ownerMenuNewItem}?category=${category.id}',
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Text('No items yet.', style: TextStyle(color: colors.inkMuted))
          else
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const Divider(),
                    _ItemRow(item: items[i]),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ItemRow extends ConsumerWidget {
  const _ItemRow({required this.item});

  final MenuItem item;

  Future<void> _setAvailable(
    BuildContext context,
    WidgetRef ref,
    bool available,
  ) async {
    final result = await ref
        .read(menuRepositoryProvider)
        .saveItem(item.copyWith(available: available));
    if (!context.mounted) return;
    result.fold(
      onSuccess: (_) {},
      onFailure: (error) => ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message))),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final symbol = ref.watch(cafeConfigProvider).currencySymbol;
    final details = [
      formatPrice(item.pricePence, symbol: symbol),
      if (item.allergens.isNotEmpty)
        '${item.allergens.length} '
            '${item.allergens.length == 1 ? 'allergen' : 'allergens'}',
      if (!item.available) 'Hidden',
    ].join(' · ');

    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(18, 4, 8, 4),
      title: Text(
        item.name,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: item.available ? colors.ink : colors.inkMuted,
        ),
      ),
      subtitle: Text(details, style: TextStyle(color: colors.inkMuted)),
      onTap: () => context.push('${Routes.ownerMenuItem}/${item.id}'),
      trailing: Switch(
        value: item.available,
        onChanged: (on) => _setAvailable(context, ref, on),
        // Read out as "Show Latte to customers, switch, on".
        thumbIcon: WidgetStateProperty.resolveWith(
          (states) => Icon(
            states.contains(WidgetState.selected)
                ? Icons.visibility
                : Icons.visibility_off,
            size: 16,
          ),
        ),
      ),
    );
  }
}
