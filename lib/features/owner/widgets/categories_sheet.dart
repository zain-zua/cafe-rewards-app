import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/result.dart';
import '../../../core/theme.dart';
import '../../../models/menu.dart';
import '../../../providers/menu_providers.dart';

/// Opens the categories sheet: add, rename, reorder and delete menu
/// categories (Hot drinks, Cold drinks, Food...).
Future<void> showCategoriesSheet(BuildContext context) => showModalBottomSheet(
  context: context,
  // Above the whole app, so the floating tab bar doesn't cover it.
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => const CategoriesSheet(),
);

class CategoriesSheet extends ConsumerWidget {
  const CategoriesSheet({super.key});

  /// Asks for a name; returns it trimmed, or null if cancelled/empty.
  static Future<String?> _askName(
    BuildContext context, {
    required String title,
    String initial = '',
  }) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(title: title, initial: initial),
    );
    final trimmed = name?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  void _report(BuildContext context, Result<void> result) {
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
    final menu = ref.watch(menuProvider).value ?? Menu.empty;
    final repo = ref.read(menuRepositoryProvider);
    final categories = menu.categories;
    final colors = context.appColors;

    Future<void> add() async {
      final name = await _askName(context, title: 'New category');
      if (name == null) return;
      final last = categories.isEmpty ? 0 : categories.last.sortOrder;
      final result = await repo.saveCategory(
        MenuCategory(id: '', name: name, sortOrder: last + 1),
      );
      if (context.mounted) _report(context, result);
    }

    Future<void> rename(MenuCategory category) async {
      final name = await _askName(
        context,
        title: 'Rename category',
        initial: category.name,
      );
      if (name == null) return;
      final result = await repo.saveCategory(category.copyWith(name: name));
      if (context.mounted) _report(context, result);
    }

    Future<void> swap(MenuCategory a, MenuCategory b) async {
      final result = await repo.swapCategories(a, b);
      if (context.mounted) _report(context, result);
    }

    Future<void> delete(MenuCategory category) async {
      final result = await repo.deleteCategory(category.id, menu);
      if (context.mounted) _report(context, result);
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Categories', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Customers see them in this order.',
              style: TextStyle(color: colors.inkMuted),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (var i = 0; i < categories.length; i++)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(categories[i].name),
                      subtitle: Text(
                        '${menu.itemsIn(categories[i].id, all: true).length} '
                        'items',
                        style: TextStyle(color: colors.inkMuted),
                      ),
                      onTap: () => rename(categories[i]),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Move ${categories[i].name} up',
                            onPressed: i == 0
                                ? null
                                : () => swap(categories[i], categories[i - 1]),
                            icon: const Icon(Icons.arrow_upward),
                          ),
                          IconButton(
                            tooltip: 'Move ${categories[i].name} down',
                            onPressed: i == categories.length - 1
                                ? null
                                : () => swap(categories[i], categories[i + 1]),
                            icon: const Icon(Icons.arrow_downward),
                          ),
                          IconButton(
                            tooltip: 'Delete ${categories[i].name}',
                            onPressed: () => delete(categories[i]),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: const Text('Add category'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for a category name. A widget of its own so it owns its text
/// controller and disposes it only once the dialog has fully closed (the
/// closing animation still draws the field).
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Name',
          hintText: 'e.g. Hot drinks',
        ),
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
