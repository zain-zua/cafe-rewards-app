import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_page.dart';
import '../../providers/auth_providers.dart';
import '../../providers/cafe_config_provider.dart';

/// Owner's Profile tab: who's signed in, the café's loyalty rules (as the
/// app and the security rules use them), and sign out.
class OwnerProfileScreen extends ConsumerWidget {
  const OwnerProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value;
    final rules = ref.watch(cafeConfigProvider).loyalty;
    final colors = context.appColors;
    final cap = rules.dailyStampCap;

    return AppPage(
      title: 'Profile',
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Owner', style: Theme.of(context).textTheme.titleLarge),
                Text(
                  user?.email ?? '',
                  style: TextStyle(color: colors.inkMuted),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Stamp card rules',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text('• ${rules.stampsPerReward} stamps = 1 free drink'),
                Text('• Up to ${rules.maxStampsPerScan} stamps per scan'),
                Text(
                  cap == null
                      ? '• No daily limit'
                      : '• At most $cap stamps per customer per day',
                ),
                const SizedBox(height: 8),
                Text(
                  'To change these, ask your developer: the app and the '
                  'security rules must change together.',
                  style: TextStyle(fontSize: 13, color: colors.inkMuted),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy policy'),
            subtitle: Text(
              'What customers are told about their data.',
              style: TextStyle(color: colors.inkMuted),
            ),
            onTap: () => context.push(Routes.privacy),
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton(
          onPressed: () => ref.read(authRepositoryProvider).signOut(),
          child: const Text('Sign out'),
        ),
      ],
    );
  }
}
