import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../providers/auth_providers.dart';
import '../../core/widgets/app_page.dart';
import 'widgets/delete_account_dialog.dart';
import 'widgets/my_data_sheet.dart';

/// Profile tab: who's signed in, the marketing choice, sign out.
/// Plus the UK GDPR rights: download my data, delete my account.
class CustomerProfileScreen extends ConsumerWidget {
  const CustomerProfileScreen({super.key});

  Future<void> _setMarketing(
    BuildContext context,
    WidgetRef ref,
    bool optIn,
  ) async {
    final result = await ref
        .read(authRepositoryProvider)
        .updateMarketingOptIn(optIn);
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
    final user = ref.watch(authStateProvider).value;
    final colors = context.appColors;
    final name = user?.name ?? '';

    return AppPage(
      title: 'Profile',
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (name.isNotEmpty)
                  Text(name, style: Theme.of(context).textTheme.titleLarge),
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
          child: SwitchListTile(
            value: user?.marketingOptIn ?? false,
            onChanged: user == null
                ? null
                : (optIn) => _setMarketing(context, ref, optIn),
            title: const Text('News and offers'),
            subtitle: Text(
              'Hear about new drinks and special offers. You can turn this '
              'off at any time.',
              style: TextStyle(color: colors.inkMuted),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.card),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 8,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('Download my data'),
                subtitle: Text(
                  'A copy of everything the app holds about you.',
                  style: TextStyle(color: colors.inkMuted),
                ),
                onTap: () => showMyDataSheet(context),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacy policy'),
                onTap: () => context.push(Routes.privacy),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton(
          onPressed: () => ref.read(authRepositoryProvider).signOut(),
          child: const Text('Sign out'),
        ),
        const SizedBox(height: 32),
        // Set apart and in red, so it isn't tapped by accident.
        Center(
          child: TextButton(
            onPressed: () => showDeleteAccountDialog(context),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete my account'),
          ),
        ),
      ],
    );
  }
}
