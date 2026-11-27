import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/widgets/glass_shell.dart';
import '../../providers/auth_providers.dart';
import '../../providers/cafe_config_provider.dart';
import '../../providers/loyalty_providers.dart';
import '../../providers/till_sync_provider.dart';
import 'scan_controller.dart';
import 'widgets/camera_view.dart';

/// The till tablet: scan (or type) a customer's code, pick how many drinks,
/// add stamps or redeem free drinks. Works offline: saves are queued on the
/// tablet and sync later. The PIN lock comes in the next step.
class StaffHomeScreen extends ConsumerWidget {
  const StaffHomeScreen({this.embedded = false, super.key});

  /// True when shown as the owner's Till tab: no Sign out here (the owner
  /// has Profile for that) and room at the bottom for the floating nav.
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(scanControllerProvider);
    // Watching this keeps the tablet's copy of customers fresh for
    // offline lookups, and says whether we're online.
    final online = ref.watch(tillOnlineProvider).value;
    final sync = ref.watch(tillSyncProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(embedded ? 'Till' : 'Scanner'),
        actions: [
          // Temporary: the real tablet stays signed in behind a PIN lock.
          if (!embedded)
            TextButton(
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              child: const Text('Sign out'),
            ),
        ],
      ),
      body: Padding(
        padding: EdgeInsets.only(
          bottom: embedded ? GlassShell.bottomPadding - 20 : 0,
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  _TillStatus(online: online, sync: sync),
                  Expanded(
                    child: switch (state) {
                      Scanning(:final message) => _ScanView(message: message),
                      LookingUp() => const Center(
                        child: CircularProgressIndicator(),
                      ),
                      CustomerFound() => _CustomerView(state: state),
                      StampsAdded() => _DoneView(state: state),
                    },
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

/// Top strip: offline notice, how many saves are waiting to sync, and any
/// queued saves the server refused. Nothing at all when all is well.
class _TillStatus extends ConsumerWidget {
  const _TillStatus({required this.online, required this.sync});

  /// Null while still finding out.
  final bool? online;
  final TillSyncState sync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final error = Theme.of(context).colorScheme.error;
    final offline = online == false;

    return Column(
      children: [
        if (offline || sync.waiting > 0)
          Semantics(
            liveRegion: true,
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.warmGrey,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(
                    offline ? Icons.cloud_off : Icons.cloud_upload_outlined,
                    color: colors.ink,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      [
                        if (offline)
                          'Offline. Stamps are saved on this tablet and sync '
                              'automatically.',
                        if (sync.waiting > 0)
                          '${sync.waiting} waiting to sync.',
                      ].join(' '),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (sync.problems.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              border: Border.all(color: error, width: 2),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final problem in sync.problems)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(problem, style: TextStyle(color: error)),
                  ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: ref
                        .read(tillSyncProvider.notifier)
                        .dismissProblems,
                    child: const Text('Got it'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Camera on top, "type the code" underneath.
class _ScanView extends ConsumerStatefulWidget {
  const _ScanView({this.message});

  final String? message;

  @override
  ConsumerState<_ScanView> createState() => _ScanViewState();
}

class _ScanViewState extends ConsumerState<_ScanView> {
  final _codeController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _submitTyped() =>
      ref.read(scanControllerProvider.notifier).codeTyped(_codeController.text);

  @override
  Widget build(BuildContext context) {
    final camera = ref.watch(cameraViewProvider);
    final controller = ref.read(scanControllerProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          "Scan the customer's code",
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: ColoredBox(
            color: Colors.black,
            // Capped height, so the typed-code field stays on screen even
            // on a small phone.
            child: SizedBox(
              height: 300,
              child: camera(context, controller.qrScanned),
            ),
          ),
        ),
        if (widget.message != null) ...[
          const SizedBox(height: 12),
          Text(
            widget.message!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 20),
        Text('Or type the code', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _codeController,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Code',
                  hintText: 'K7QM-3XRA',
                ),
                onSubmitted: (_) => _submitTyped(),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(onPressed: _submitTyped, child: const Text('Find')),
          ],
        ),
      ],
    );
  }
}

/// Who the customer is and how many drinks to stamp.
class _CustomerView extends ConsumerWidget {
  const _CustomerView({required this.state});

  final CustomerFound state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(cafeConfigProvider).loyalty;
    final controller = ref.read(scanControllerProvider.notifier);
    final text = Theme.of(context).textTheme;
    final card = state.card;
    final name = card.name.isEmpty ? 'Customer' : card.name;
    final capReached = state.maxQuantity == 0;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(name, style: text.headlineMedium),
        const SizedBox(height: 8),
        Text(
          '${rules.stampsTowardsNext(card.stampCount)} / '
          '${rules.stampsPerReward} stamps',
          style: text.titleMedium,
        ),
        Text(
          rules.dailyStampCap == null
              ? 'Today: ${card.stampsToday}'
              : 'Today: ${card.stampsToday} of ${rules.dailyStampCap}',
          style: text.bodyMedium,
        ),
        if (state.notice != null) ...[
          const SizedBox(height: 16),
          _Notice(text: state.notice!),
        ],
        if (rules.rewardsAvailable(card.stampCount) > 0) ...[
          const SizedBox(height: 20),
          _FreeDrinksBanner(state: state),
        ],
        const SizedBox(height: 28),
        if (capReached)
          Text(
            'Daily limit reached. No more stamps today.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          )
        else ...[
          Text('How many drinks?', style: text.titleSmall),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.filledTonal(
                iconSize: 32,
                tooltip: 'One fewer',
                onPressed: state.quantity > 1 && !state.isSaving
                    ? () => controller.setQuantity(state.quantity - 1)
                    : null,
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 96,
                child: Text(
                  '${state.quantity}',
                  textAlign: TextAlign.center,
                  style: text.displaySmall,
                  semanticsLabel: '${state.quantity} drinks',
                ),
              ),
              IconButton.filledTonal(
                iconSize: 32,
                tooltip: 'One more',
                onPressed: state.quantity < state.maxQuantity && !state.isSaving
                    ? () => controller.setQuantity(state.quantity + 1)
                    : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          // Only shown when a daily limit is what's holding it back.
          if (state.maxQuantity < rules.maxStampsPerScan) ...[
            const SizedBox(height: 8),
            Text(
              'Up to ${state.maxQuantity} more today.',
              textAlign: TextAlign.center,
            ),
          ],
        ],
        if (state.error != null) ...[
          const SizedBox(height: 16),
          Text(
            state.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 28),
        if (!capReached)
          FilledButton(
            onPressed: state.isSaving ? null : controller.addStamps,
            style: FilledButton.styleFrom(
              shape: const StadiumBorder(),
              minimumSize: const Size.fromHeight(56),
            ),
            child: state.isSaving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    state.quantity == 1
                        ? 'Add 1 stamp'
                        : 'Add ${state.quantity} stamps',
                  ),
          ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: state.isSaving ? null : controller.reset,
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

/// Confirmation, then on to the next customer.
class _DoneView extends ConsumerWidget {
  const _DoneView({required this.state});

  final StampsAdded state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(cafeConfigProvider).loyalty;
    final text = Theme.of(context).textTheme;
    final name = state.card.name.isEmpty ? 'Customer' : state.card.name;
    final rewards = rules.rewardsAvailable(state.newCount);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 24),
        Icon(
          Icons.check_circle,
          size: 72,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 16),
        Text(
          state.added == 1 ? '1 stamp added' : '${state.added} stamps added',
          style: text.headlineSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          '$name now has ${rules.stampsTowardsNext(state.newCount)} / '
          '${rules.stampsPerReward}.',
          textAlign: TextAlign.center,
        ),
        if (!state.synced) ...[
          const SizedBox(height: 8),
          Text(
            'Saved on this tablet. It will sync when the wifi is back.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.appColors.inkMuted),
          ),
        ],
        if (rewards > 0) ...[
          const SizedBox(height: 8),
          Text(
            rewards == 1
                ? 'They have a free drink ready!'
                : 'They have $rewards free drinks ready!',
            style: text.titleMedium,
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 32),
        if (rewards > 0) ...[
          // Back to their card, where the free drink can be redeemed.
          OutlinedButton.icon(
            onPressed: ref
                .read(scanControllerProvider.notifier)
                .continueWithCustomer,
            icon: const Icon(Icons.card_giftcard),
            label: const Text('Redeem a free drink'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
          ),
          const SizedBox(height: 12),
        ],
        FilledButton(
          onPressed: ref.read(scanControllerProvider.notifier).reset,
          style: FilledButton.styleFrom(
            shape: const StadiumBorder(),
            minimumSize: const Size.fromHeight(56),
          ),
          child: const Text('Next customer'),
        ),
      ],
    );
  }
}

/// "2 free drinks ready" with a Redeem button (asks first, so a stray tap
/// can't use up a customer's free drink).
class _FreeDrinksBanner extends ConsumerWidget {
  const _FreeDrinksBanner({required this.state});

  final CustomerFound state;

  /// "1 free drink" / "2 free drinks".
  static String _drinks(int n) => n == 1 ? '1 free drink' : '$n free drinks';

  Future<void> _confirmAndRedeem(BuildContext context, WidgetRef ref) async {
    final name = state.card.name.isEmpty ? 'this customer' : state.card.name;
    final count = state.redeemCount;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          count == 1 ? 'Redeem a free drink?' : 'Redeem free drinks?',
        ),
        content: Text('Redeem ${_drinks(count)} for $name?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Redeem'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await ref.read(scanControllerProvider.notifier).redeemReward();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(cafeConfigProvider).loyalty;
    final colors = context.appColors;
    final rewards = rules.rewardsAvailable(state.card.stampCount);
    final controller = ref.read(scanControllerProvider.notifier);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.accent,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.card_giftcard, color: colors.cream, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  rewards == 1
                      ? '1 free drink ready'
                      : '$rewards free drinks ready',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(color: colors.cream),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            rewards == 1
                ? 'Ask if they would like to use it now.'
                : 'Ask how many they would like to use now.',
            style: TextStyle(color: colors.cream),
          ),
          // Choose how many, only when there's more than one to choose.
          if (rewards > 1) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filled(
                  tooltip: 'One fewer free drink',
                  style: IconButton.styleFrom(
                    backgroundColor: colors.cream,
                    foregroundColor: colors.accent,
                  ),
                  onPressed: state.redeemCount > 1 && !state.isSaving
                      ? () => controller.setRedeemCount(state.redeemCount - 1)
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                SizedBox(
                  width: 72,
                  child: Text(
                    '${state.redeemCount}',
                    textAlign: TextAlign.center,
                    semanticsLabel: _drinks(state.redeemCount),
                    style: Theme.of(
                      context,
                    ).textTheme.headlineSmall?.copyWith(color: colors.cream),
                  ),
                ),
                IconButton.filled(
                  tooltip: 'One more free drink',
                  style: IconButton.styleFrom(
                    backgroundColor: colors.cream,
                    foregroundColor: colors.accent,
                  ),
                  onPressed: state.redeemCount < rewards && !state.isSaving
                      ? () => controller.setRedeemCount(state.redeemCount + 1)
                      : null,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: state.isSaving
                ? null
                : () => _confirmAndRedeem(context, ref),
            style: FilledButton.styleFrom(
              backgroundColor: colors.cream,
              foregroundColor: colors.accent,
            ),
            child: Text('Redeem ${_drinks(state.redeemCount)}'),
          ),
        ],
      ),
    );
  }
}

/// A short green-tick confirmation inside the customer card.
class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      liveRegion: true, // read out by screen readers when it appears
      child: Row(
        children: [
          Icon(Icons.check_circle, color: colors.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: colors.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
