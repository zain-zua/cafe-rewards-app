import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme.dart';
import '../../../providers/privacy_providers.dart';

/// Opens "Download my data": a copy of everything the app holds about the
/// customer (UK GDPR right of access), as JSON they can copy.
Future<void> showMyDataSheet(BuildContext context) => showModalBottomSheet(
  context: context,
  useRootNavigator: true, // above the floating tab bar
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => const MyDataSheet(),
);

class MyDataSheet extends ConsumerStatefulWidget {
  const MyDataSheet({super.key});

  @override
  ConsumerState<MyDataSheet> createState() => _MyDataSheetState();
}

class _MyDataSheetState extends ConsumerState<MyDataSheet> {
  String? _json;
  String? _error;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await ref.read(privacyRepositoryProvider).exportMyData();
    if (!mounted) return;
    setState(
      () => result.fold(
        onSuccess: (json) => _json = json,
        onFailure: (error) => _error = error.message,
      ),
    );
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _json!));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final json = _json;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Your data', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Everything this app holds about you: your profile, your stamp '
              'card and its history. Copy it to keep or send it anywhere.',
              style: TextStyle(color: colors.inkMuted),
            ),
            const SizedBox(height: 16),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            else if (json == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.45,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.warmGrey,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.all(12),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      json,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _copy,
                icon: Icon(_copied ? Icons.check : Icons.copy),
                label: Text(_copied ? 'Copied' : 'Copy my data'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
