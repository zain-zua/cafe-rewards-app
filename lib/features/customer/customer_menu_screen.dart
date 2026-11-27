import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/allergens.dart';
import '../../core/formatting.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_page.dart';
import '../../models/menu.dart';
import '../../providers/cafe_config_provider.dart';
import '../../providers/menu_providers.dart';

/// Customer's Menu tab: the café's menu as the owner set it up (hidden
/// items left out), with category chips and an allergen filter. Works
/// offline from the phone's copy of the menu.
class CustomerMenuScreen extends ConsumerStatefulWidget {
  const CustomerMenuScreen({super.key});

  @override
  ConsumerState<CustomerMenuScreen> createState() => _CustomerMenuScreenState();
}

class _CustomerMenuScreenState extends ConsumerState<CustomerMenuScreen> {
  /// Null = "All".
  String? _categoryId;

  /// Items containing any of these are hidden.
  Set<Allergen> _avoid = {};

  bool _passesFilter(MenuItem item) =>
      item.allergens.intersection(_avoid).isEmpty;

  Future<void> _chooseAllergens() async {
    final chosen = await showModalBottomSheet<Set<Allergen>>(
      context: context,
      // Above the floating tab bar.
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AllergenSheet(initial: _avoid),
    );
    if (chosen != null) setState(() => _avoid = chosen);
  }

  @override
  Widget build(BuildContext context) {
    final menu = ref.watch(menuProvider);
    final colors = context.appColors;

    return AppPage(
      title: 'Menu',
      children: switch (menu) {
        AsyncData(:final value) => _content(value),
        AsyncError() => [
          Text(
            "Couldn't load the menu. Check your connection.",
            style: TextStyle(color: colors.inkMuted),
          ),
        ],
        _ => [const Center(child: CircularProgressIndicator())],
      },
    );
  }

  List<Widget> _content(Menu menu) {
    final colors = context.appColors;
    // Only categories with something customers can order.
    final categories = [
      for (final category in menu.categories)
        if (menu.itemsIn(category.id).isNotEmpty) category,
    ];
    if (categories.isEmpty) return const [_ComingSoon()];

    // Forget a chosen category that has since emptied.
    final selected = categories.any((c) => c.id == _categoryId)
        ? _categoryId
        : null;
    final shown = selected == null
        ? categories
        : categories.where((c) => c.id == selected).toList();
    final avoiding = [
      for (final a in Allergen.values)
        if (_avoid.contains(a)) a.label,
    ];

    return [
      // Category chips.
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(
          children: [
            _CategoryChip(
              label: 'All',
              selected: selected == null,
              onTap: () => setState(() => _categoryId = null),
            ),
            for (final category in categories)
              _CategoryChip(
                label: category.name,
                selected: selected == category.id,
                onTap: () => setState(() => _categoryId = category.id),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      // Allergen filter (a Wrap, so large text flows onto two lines).
      Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            onPressed: _chooseAllergens,
            icon: const Icon(Icons.no_food_outlined),
            label: Text(
              _avoid.isEmpty ? 'Allergens' : 'Allergens (${_avoid.length})',
            ),
            style: OutlinedButton.styleFrom(minimumSize: const Size(64, 44)),
          ),
          if (_avoid.isNotEmpty) ...[
            TextButton(
              onPressed: () => setState(() => _avoid = {}),
              child: const Text('Clear'),
            ),
          ],
        ],
      ),
      if (avoiding.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
          'Hiding items with: ${avoiding.join(', ')}',
          style: TextStyle(color: colors.inkMuted),
        ),
      ],
      const SizedBox(height: 16),
      for (final category in shown) ...[
        if (selected == null) ...[
          Semantics(
            header: true,
            child: Text(
              category.name,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 10),
        ],
        _ItemGrid(
          items: menu.itemsIn(category.id).where(_passesFilter).toList(),
        ),
        const SizedBox(height: 20),
      ],
      Text(
        'Allergen information comes from the café. If you have an allergy, '
        'please tell the team when you order.',
        style: TextStyle(fontSize: 13, color: colors.inkMuted),
      ),
    ];
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            Icon(Icons.local_cafe_outlined, size: 48, color: colors.accent),
            const SizedBox(height: 12),
            Text(
              'Our menu is coming soon',
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              "You'll be able to browse drinks and food right here.",
              style: TextStyle(color: colors.inkMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// A pill chip, in the café's accent colour when selected.
class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? colors.accent : colors.warmGrey,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              alignment: Alignment.center,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? colors.cream : colors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemGrid extends StatelessWidget {
  const _ItemGrid({required this.items});

  final List<MenuItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Text(
        'Nothing here without those allergens.',
        style: TextStyle(color: context.appColors.inkMuted),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final width = (constraints.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final item in items)
              SizedBox(
                width: width,
                child: _ItemCard(item: item),
              ),
          ],
        );
      },
    );
  }
}

class _ItemCard extends ConsumerWidget {
  const _ItemCard({required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final symbol = ref.watch(cafeConfigProvider).currencySymbol;
    final price = formatPrice(item.pricePence, symbol: symbol);

    return Semantics(
      button: true,
      label: '${item.name}, $price',
      excludeSemantics: true,
      child: Material(
        color: colors.warmGrey,
        borderRadius: BorderRadius.circular(AppRadii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _showDetails(context, item, price),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // No photos on the free plan: a calm icon panel instead.
              Container(
                height: 96,
                width: double.infinity,
                color: colors.accent.withValues(alpha: 0.08),
                child: Icon(
                  Icons.local_cafe_outlined,
                  size: 36,
                  color: colors.accent,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(price, style: TextStyle(color: colors.inkMuted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static void _showDetails(BuildContext context, MenuItem item, String price) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (context) {
        final colors = context.appColors;
        final allergens = [
          for (final a in Allergen.values)
            if (item.allergens.contains(a)) a.label,
        ];
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    Text(price, style: Theme.of(context).textTheme.titleLarge),
                  ],
                ),
                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(item.description),
                ],
                const SizedBox(height: 16),
                Text(
                  'Allergens',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  allergens.isEmpty
                      ? 'None of the 14 main allergens listed.'
                      : 'Contains: ${allergens.join(', ')}',
                  style: TextStyle(color: colors.inkMuted),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Choose allergens to avoid; returns the new set (or null if dismissed).
class _AllergenSheet extends StatefulWidget {
  const _AllergenSheet({required this.initial});

  final Set<Allergen> initial;

  @override
  State<_AllergenSheet> createState() => _AllergenSheetState();
}

class _AllergenSheetState extends State<_AllergenSheet> {
  late final Set<Allergen> _chosen = {...widget.initial};

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Hide items containing',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Choose any allergens you want to avoid.',
              style: TextStyle(color: colors.inkMuted),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final allergen in Allergen.values)
                      FilterChip(
                        label: Text(allergen.label),
                        selected: _chosen.contains(allergen),
                        onSelected: (on) => setState(
                          () => on
                              ? _chosen.add(allergen)
                              : _chosen.remove(allergen),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context, _chosen),
              child: const Text('Show menu'),
            ),
          ],
        ),
      ),
    );
  }
}
