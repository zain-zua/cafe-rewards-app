import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/auth_providers.dart';

/// "Continue with Google" — used on both sign-in and sign-up, since the
/// same flow creates the account the first time. On success there's
/// nothing to do here: the router sees the new user and navigates.
class GoogleSignInButton extends ConsumerStatefulWidget {
  const GoogleSignInButton({super.key});

  @override
  ConsumerState<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends ConsumerState<GoogleSignInButton> {
  bool _isBusy = false;

  Future<void> _signIn() async {
    setState(() => _isBusy = true);
    final result = await ref.read(authRepositoryProvider).signInWithGoogle();
    if (!mounted) return;
    setState(() => _isBusy = false);

    result.fold(
      onSuccess: (_) {},
      onFailure: (error) {
        if (error.code == 'cancelled') return; // user closed the window
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: _isBusy ? null : _signIn,
      icon: _isBusy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.account_circle_outlined),
      label: const Text('Continue with Google'),
    );
  }
}
