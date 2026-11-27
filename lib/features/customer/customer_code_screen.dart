import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/constants.dart';
import '../../core/customer_code.dart';
import '../../core/theme.dart';
import '../../providers/auth_providers.dart';
import '../../providers/cafe_config_provider.dart';

/// "Show my code", full screen: the QR staff scan, the code written out in
/// case the camera can't read it, and the customer's stamp count.
class CustomerCodeScreen extends ConsumerStatefulWidget {
  const CustomerCodeScreen({super.key});

  @override
  ConsumerState<CustomerCodeScreen> createState() => _CustomerCodeScreenState();
}

class _CustomerCodeScreenState extends ConsumerState<CustomerCodeScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    // Accounts made before codes existed get one now. Once it's saved,
    // the profile stream updates and the screen shows it.
    final user = ref.read(authStateProvider).value;
    if (user != null && user.customerCode == null) _createCode();
  }

  Future<void> _createCode() async {
    final result = await ref.read(authRepositoryProvider).ensureCustomerCode();
    if (!mounted) return;
    result.fold(
      onSuccess: (_) {},
      onFailure: (error) => setState(() => _error = error.message),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).value;
    final rules = ref.watch(cafeConfigProvider).loyalty;
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final code = user?.customerCode;
    final stamps = rules.stampsTowardsNext(user?.stampCount ?? 0);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton.filledTonal(
                    tooltip: 'Back',
                    iconSize: 22,
                    style: IconButton.styleFrom(
                      backgroundColor: colors.warmGrey,
                      foregroundColor: colors.ink,
                      fixedSize: const Size(48, 48),
                    ),
                    // Opened from Home: go back. Opened directly (a web
                    // link): there's nothing to go back to, so go Home.
                    onPressed: () => context.canPop()
                        ? context.pop()
                        : context.go(Routes.customerHome),
                    icon: const Icon(Icons.arrow_back),
                  ),
                ),
                const SizedBox(height: 20),
                Semantics(
                  header: true,
                  child: Text('Your code', style: text.headlineMedium),
                ),
                const SizedBox(height: 6),
                Text(
                  'Show this to our team at the till to collect stamps or '
                  'a free drink.',
                  style: TextStyle(fontSize: 16, color: colors.inkMuted),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: colors.creamLight,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: colors.ink.withValues(alpha: 0.08),
                    ),
                  ),
                  child: code != null
                      ? Column(
                          children: [
                            // Plain dark-on-white QR: scanners need strong
                            // contrast, whatever the café's colours are.
                            QrImageView(
                              data: CustomerCode.toQrData(code),
                              size: 240,
                              backgroundColor: Colors.white,
                              semanticsLabel:
                                  'QR code for ${CustomerCode.format(code)}',
                            ),
                            const SizedBox(height: 20),
                            if ((user?.name ?? '').isNotEmpty)
                              Text(user!.name, style: text.titleMedium),
                            SelectableText(
                              CustomerCode.format(code),
                              style: text.headlineSmall?.copyWith(
                                letterSpacing: 4,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Your personal loyalty code',
                              style: TextStyle(color: colors.inkMuted),
                            ),
                          ],
                        )
                      : Center(
                          child: _error != null
                              ? Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                )
                              : const Padding(
                                  padding: EdgeInsets.all(32),
                                  child: CircularProgressIndicator(),
                                ),
                        ),
                ),
                const SizedBox(height: 20),
                Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check, size: 20, color: colors.accent),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '$stamps / ${rules.stampsPerReward} stamps collected',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: colors.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
