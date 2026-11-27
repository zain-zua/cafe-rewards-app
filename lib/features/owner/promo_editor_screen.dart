import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/formatting.dart';
import '../../core/result.dart';
import '../../core/theme.dart';
import '../../core/uk_day.dart';
import '../../models/promo.dart';
import '../../providers/promo_providers.dart';

/// Add or edit one offer. With [promoId] it edits that offer; without, it
/// adds a new one.
class PromoEditorScreen extends ConsumerWidget {
  const PromoEditorScreen({this.promoId, super.key});

  final String? promoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promos = ref.watch(promosProvider);
    return switch (promos) {
      AsyncData(:final value) => _Editor(
        key: ValueKey(promoId ?? 'new'),
        existing: promoId == null
            ? null
            : value.where((p) => p.id == promoId).firstOrNull,
        isNew: promoId == null,
      ),
      AsyncError() => const Scaffold(
        body: Center(child: Text("Couldn't load offers.")),
      ),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({required this.existing, required this.isNew, super.key});

  final Promo? existing;
  final bool isNew;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _description = TextEditingController(
    text: widget.existing?.description,
  );
  late bool _active = widget.existing?.active ?? true;
  late String? _endsOn = widget.existing?.endsOn;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  void _close() =>
      context.canPop() ? context.pop() : context.go(Routes.ownerOffers);

  void _showError(AppException error) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(error.message)));

  Future<void> _pickEndDate() async {
    final today = DateTime.now();
    final current = _endsOn == null ? null : DateTime.tryParse(_endsOn!);
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? today,
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: DateTime(today.year + 2, 12, 31),
      helpText: 'Last day of the offer',
    );
    if (picked != null) setState(() => _endsOn = dayString(picked));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final promo = Promo(
      id: widget.existing?.id ?? '',
      title: _title.text,
      description: _description.text,
      active: _active,
      endsOn: _endsOn,
    );
    setState(() => _saving = true);
    final result = await ref.read(promoRepositoryProvider).savePromo(promo);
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
        title: const Text('Delete this offer?'),
        content: Text(
          '"${existing.title}" will disappear. To pause it instead, switch '
          'off "Show to customers".',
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
        .read(promoRepositoryProvider)
        .deletePromo(existing.id);
    if (!mounted) return;
    result.fold(onSuccess: (_) => _close(), onFailure: _showError);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    if (!widget.isNew && widget.existing == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This offer no longer exists.')),
      );
    }

    final ended =
        _endsOn != null && _endsOn!.compareTo(ukDay(DateTime.now())) < 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? 'New offer' : 'Edit offer'),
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
              // Not a ListView: that would drop fields scrolled off screen.
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _title,
                      textCapitalization: TextCapitalization.sentences,
                      maxLength: 60,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        hintText: 'e.g. 2-for-1 lattes before 10am',
                      ),
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? 'Give it a title'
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
                        labelText: 'Details (optional)',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: SwitchListTile(
                        value: _active,
                        onChanged: (value) => setState(() => _active = value),
                        title: const Text('Show to customers'),
                        subtitle: Text(
                          'Switch off to pause it without deleting.',
                          style: TextStyle(color: colors.inkMuted),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.card),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.card),
                        ),
                        leading: const Icon(Icons.event),
                        title: Text(
                          _endsOn == null
                              ? 'No end date'
                              : 'Until ${formatDay(_endsOn!)}',
                        ),
                        subtitle: Text(
                          ended
                              ? 'This date has passed: customers no longer see it.'
                              : 'It disappears from customers\' Home after this day.',
                          style: TextStyle(color: colors.inkMuted),
                        ),
                        onTap: _pickEndDate,
                        trailing: _endsOn == null
                            ? const Icon(Icons.chevron_right)
                            : IconButton(
                                tooltip: 'Remove end date',
                                icon: const Icon(Icons.clear),
                                onPressed: () => setState(() => _endsOn = null),
                              ),
                      ),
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
                        child: const Text('Delete offer'),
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
