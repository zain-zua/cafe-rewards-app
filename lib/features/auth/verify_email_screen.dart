import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/auth_providers.dart';

/// "Check your email" — shown to signed-in users who haven't clicked the
/// verification link yet. Checks every few seconds; once the link is
/// clicked, the router moves them on automatically.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  /// How often to ask Firebase whether the link has been clicked.
  static const checkInterval = Duration(seconds: 5);

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  Timer? _timer;
  bool _isSending = false;
  bool _isChecking = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      VerifyEmailScreen.checkInterval,
      (_) => ref.read(authRepositoryProvider).refreshEmailVerified(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    setState(() {
      _isSending = true;
      _message = null;
    });
    final result = await ref
        .read(authRepositoryProvider)
        .resendVerificationEmail();
    if (!mounted) return;
    setState(() {
      _isSending = false;
      _message = result.fold(
        onSuccess: (_) => 'Sent! Check your inbox (and spam folder).',
        onFailure: (error) => error.message,
      );
    });
  }

  /// "I've verified" button: check straight away instead of waiting for
  /// the timer. If verified, the router navigates and this screen closes.
  Future<void> _checkNow() async {
    setState(() {
      _isChecking = true;
      _message = null;
    });
    await ref.read(authRepositoryProvider).refreshEmailVerified();
    if (!mounted) return;
    setState(() {
      _isChecking = false;
      _message = "Not verified yet. Click the link in the email first.";
    });
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authStateProvider).value?.email ?? 'your email';

    return Scaffold(
      appBar: AppBar(title: const Text('Verify your email')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.mark_email_unread_outlined, size: 64),
                  const SizedBox(height: 16),
                  Text(
                    'We sent a link to $email. Click it to finish setting up '
                    'your account — this page will continue by itself.',
                    textAlign: TextAlign.center,
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 16),
                    Text(_message!, textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _isChecking ? null : _checkNow,
                    child: const Text("I've verified"),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _isSending ? null : _resend,
                    child: const Text('Resend email'),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => ref.read(authRepositoryProvider).signOut(),
                    child: const Text('Use a different account'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
