import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme.dart';
import '../../../providers/auth_providers.dart';
import '../../../providers/cafe_config_provider.dart';
import '../../../providers/privacy_providers.dart';

/// "Delete my account": says what will be lost, asks for the password
/// (or a Google sign-in), then deletes. On success the app returns to
/// sign-in by itself, because the user is signed out.
Future<void> showDeleteAccountDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const DeleteAccountDialog());

class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({super.key});

  @override
  ConsumerState<DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _deleting = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _deleting = true;
      _error = null;
    });
    final result = await ref
        .read(privacyRepositoryProvider)
        .deleteMyAccount(password: _password.text);
    if (!mounted) return;
    result.fold(
      onSuccess: (_) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(
          const SnackBar(content: Text('Your account has been deleted.')),
        );
      },
      onFailure: (error) => setState(() {
        _deleting = false;
        _error = error.message;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final error = Theme.of(context).colorScheme.error;
    final rules = ref.watch(cafeConfigProvider).loyalty;
    final stamps = ref.watch(authStateProvider).value?.stampCount ?? 0;
    final rewards = rules.rewardsAvailable(stamps);
    final withPassword = ref
        .read(privacyRepositoryProvider)
        .signsInWithPassword;

    return AlertDialog(
      title: const Text('Delete your account?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              stamps == 0
                  ? 'Your account, loyalty code and profile will be deleted. '
                        'This cannot be undone.'
                  : 'You will lose your $stamps '
                        '${stamps == 1 ? 'stamp' : 'stamps'}'
                        '${rewards > 0 ? ', including $rewards free '
                                  '${rewards == 1 ? 'drink' : 'drinks'}' : ''}'
                        '. Your account, loyalty code and profile will be '
                        'deleted. This cannot be undone.',
            ),
            const SizedBox(height: 16),
            if (withPassword)
              TextField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(
                  labelText: 'Your password, to confirm',
                ),
                onSubmitted: (_) => _deleting ? null : _delete(),
              )
            else
              Text(
                "You'll be asked to sign in with Google again to confirm.",
                style: TextStyle(color: colors.inkMuted),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.of(context).pop(),
          child: const Text('Keep my account'),
        ),
        FilledButton(
          onPressed: _deleting ? null : _delete,
          style: FilledButton.styleFrom(backgroundColor: error),
          child: _deleting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Delete'),
        ),
      ],
    );
  }
}
