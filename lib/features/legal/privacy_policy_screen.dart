import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../providers/cafe_config_provider.dart';

/// The privacy policy, filled in from the café's [CafeLegal] details.
///
/// A sensible UK GDPR template for how this app works, not legal advice:
/// each café should have it checked before launch.
class PrivacyPolicyScreen extends ConsumerWidget {
  const PrivacyPolicyScreen({super.key});

  /// Change this whenever the policy text changes.
  static const lastUpdated = '25 November 2026';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cafe = ref.watch(cafeConfigProvider);
    final legal = cafe.legal;
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;

    Widget heading(String title) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 6),
      child: Semantics(
        header: true,
        child: Text(title, style: text.titleLarge),
      ),
    );
    Widget para(String body) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(body, style: const TextStyle(height: 1.4)),
    );
    Widget bullet(String body) => Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('•  '),
          Expanded(child: Text(body, style: const TextStyle(height: 1.4))),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy policy'),
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(Routes.splash),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              children: [
                Text(
                  'Last updated $lastUpdated',
                  style: TextStyle(color: colors.inkMuted),
                ),
                heading('Who we are'),
                para(
                  '${legal.businessName} ("we") runs ${cafe.displayName} and '
                  'this app. We are the controller of your personal data '
                  'under UK data protection law (UK GDPR).',
                ),
                para('Address: ${legal.address}'),
                para('Privacy questions and requests: ${legal.privacyEmail}'),
                heading('What we collect'),
                bullet(
                  'Your account: your name, your email address and a '
                  'password. Passwords are handled by Google Firebase '
                  'Authentication; we never see them. If you sign in with '
                  'Google, we receive your name and email from Google.',
                ),
                bullet(
                  'Your stamp card: a random customer code (shown as your QR '
                  'code), how many stamps you have, and a record of each '
                  'time stamps were added or a free drink was redeemed, '
                  'with the date and time.',
                ),
                bullet(
                  'Your choice about marketing: whether you said yes to '
                  'news and offers.',
                ),
                para(
                  'We do not collect payment details, your location or your '
                  'contacts.',
                ),
                heading('Why we use it'),
                bullet(
                  'To run your loyalty card: adding stamps, giving free '
                  'drinks and showing your history (to perform our '
                  'agreement with you).',
                ),
                bullet(
                  'To prevent misuse, such as the same stamp being counted '
                  'twice (our legitimate interest in a fair scheme).',
                ),
                bullet(
                  'To send news and offers, only if you said yes (your '
                  'consent). You can change your mind at any time in '
                  'Profile.',
                ),
                heading('Who sees it'),
                bullet(
                  'Our team at the till sees your name and stamp card only '
                  'when they scan your code to serve you.',
                ),
                bullet(
                  'The owner sees totals for the business (for example, '
                  'stamps given today), not a list of customers.',
                ),
                bullet(
                  'Google Firebase stores the app\'s data for us, in London '
                  '(UK), as our processor. We do not sell your data.',
                ),
                heading('How long we keep it'),
                para(
                  'We keep your account while you use it. If you delete your '
                  'account, we delete your name, email, customer code and '
                  'profile. Records of stamps and free drinks are kept for '
                  'our accounts, but with nothing left that identifies you.',
                ),
                heading('Your rights'),
                bullet('Get a copy of your data: Profile > Download my data.'),
                bullet(
                  'Correct it, delete it, or object to how we use it: '
                  'contact us at ${legal.privacyEmail}.',
                ),
                bullet('Withdraw consent to marketing at any time in Profile.'),
                bullet(
                  'Complain to the Information Commissioner\'s Office '
                  '(ico.org.uk) if you are unhappy with how we use your '
                  'data.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
