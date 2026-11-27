import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/allergens.dart';
import '../../core/constants.dart';
import '../../core/formatting.dart';
import '../../core/result.dart';
import '../../core/theme.dart';
import '../../models/menu.dart';
import '../../providers/cafe_config_provider.dart';
import '../../providers/menu_providers.dart';

/// Add or edit one menu item. With [itemId] it edits that item; without,
/// it adds a new one (in [categoryId] if given).
class MenuItemEditorScreen extends ConsumerWidget {
  const MenuItemEditorScreen({this.itemId, this.categoryId, super.key});

  final String? itemId;
  final String? categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final menu = ref.watch(menuProvider);
    return switch (menu) {
      AsyncData(:final value) => _Editor(
        // A new key per item, so switching items starts a fresh form.
        key: ValueKey(itemId ?? 'new'),
        menu: value,
        existing: itemId == null
            ? null
            : value.items.where((i) => i.id == itemId).firstOrNull,
        categoryId: categoryId,
        isNew: itemId == null,
      ),
      AsyncError() => const Scaffold(
        body: Center(child: Text("Couldn't load the menu.")),
      ),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({
    required this.menu,
    required this.existing,
    required this.categoryId,
    required this.isNew,
    super.key,
  });

  final Menu menu;

  /// Null when adding (or when the item was deleted elsewhere).
  final MenuItem? existing;
  final String? categoryId;
  final bool isNew;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _description = TextEditingController(
    text: widget.existing?.description,
  );
  late final _price = TextEditingController(
    text: widget.existing == null
        ? ''
        : formatPrice(widget.existing!.pricePence, symbol: ''),
  );
  late String? _categoryId =
      widget.existing?.categoryId ??
      widget.categoryId ??
      widget.menu.categories.firstOrNull?.id;
  late bool _available = widget.existing?.available ?? true;
  late final Set<Allergen> _allergens = {...?widget.existing?.allergens};
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _price.dispose();
    super.dispose();
  }

  void _close() =>
      context.canPop() ? context.pop() : context.go(Routes.ownerMenu);

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final categoryId = _categoryId!;
    final existing = widget.existing;

    // New items go to the end of their category.
    final inCategory = widget.menu.itemsIn(categoryId, all: true);
    final nextOrder = inCategory.isEmpty
        ? 1
        : inCategory.map((i) => i.sortOrder).reduce((a, b) => a > b ? a : b) +
              1;

    final item = MenuItem(
      id: existing?.id ?? '',
      name: _name.text,
      description: _description.text,
      pricePence: parsePrice(_price.text)!,
      categoryId: categoryId,
      available: _available,
      sortOrder: existing != null && existing.categoryId == categoryId
          ? existing.sortOrder
          : nextOrder,
      allergens: _allergens,
    );

    setState(() => _saving = true);
    final result = await ref.read(menuRepositoryProvider).saveItem(item);
    if (!mounted) return;
    setState(() => _saving = false);
    result.fold(onSuccess: (_) => _close(), onFailure: _showError);
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this item?'),
        content: Text(
          '"${existing.name}" will disappear from the menu. To hide it for '
          'a while instead, switch off "Show to customers".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!(confirmed ?? false) || !mounted) return;
    final result = await ref
        .read(menuRepositoryProvider)
        .deleteItem(existing.id);
    if (!mounted) return;
    result.fold(onSuccess: (_) => _close(), onFailure: _showError);
  }

  void _showError(AppException error) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(error.message)));

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final symbol = ref.watch(cafeConfigProvider).currencySymbol;
    final categories = widget.menu.categories;

    if (!widget.isNew && widget.existing == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This item no longer exists.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? 'New item' : 'Edit item'),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: _close,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _formKey,
              // Not a ListView: that would drop fields scrolled off screen,
              // and the form could then skip checking them.
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _name,
                      textCapitalization: TextCapitalization.sentences,
                      maxLength: 60,
                      decoration: const InputDecoration(labelText: 'Name'),
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? 'Give it a name'
                          : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _description,
                      textCapitalization: TextCapitalization.sentences,
                      maxLength: 200,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _price,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Price',
                        prefixText: symbol,
                        hintText: '2.80',
                      ),
                      validator: (value) {
                        final pence = parsePrice(value ?? '');
                        if (pence == null) return 'Type a price like 2.80';
                        if (pence > 100000) return 'That looks too high';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _categoryId,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: [
                        for (final category in categories)
                          DropdownMenuItem(
                            value: category.id,
                            child: Text(category.name),
                          ),
                      ],
                      onChanged: (value) => setState(() => _categoryId = value),
                      validator: (value) =>
                          value == null ? 'Choose a category' : null,
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: SwitchListTile(
                        value: _available,
                        onChanged: (value) =>
                            setState(() => _available = value),
                        title: const Text('Show to customers'),
                        subtitle: Text(
                          'Switch off when sold out or out of season.',
                          style: TextStyle(color: colors.inkMuted),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.card),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Allergens',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tick every allergen this item contains.',
                      style: TextStyle(color: colors.inkMuted),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final allergen in Allergen.values)
                          FilterChip(
                            label: Text(allergen.label),
                            selected: _allergens.contains(allergen),
                            onSelected: (on) => setState(
                              () => on
                                  ? _allergens.add(allergen)
                                  : _allergens.remove(allergen),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save'),
                    ),
                    if (!widget.isNew) ...[
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _saving ? null : _delete,
                        style: TextButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        ),
                        child: const Text('Delete item'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
