import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cafe_config.dart';
import '../../core/customer_code.dart';
import '../../models/customer_card.dart';
import '../../providers/cafe_config_provider.dart';
import '../../providers/loyalty_providers.dart';

/// Where the till is in serving one customer. `sealed` means these are
/// the only possible states, so the screen's `switch` must handle each.
sealed class ScanState {
  const ScanState();
}

/// Waiting for a QR code or a typed code. [message] explains why the last
/// attempt didn't work (unknown code, no connection...).
class Scanning extends ScanState {
  const Scanning({this.message});
  final String? message;
}

class LookingUp extends ScanState {
  const LookingUp();
}

/// Customer found: staff choose how many drinks.
class CustomerFound extends ScanState {
  const CustomerFound({
    required this.card,
    required this.quantity,
    required this.maxQuantity,
    this.redeemCount = 1,
    this.isSaving = false,
    this.error,
    this.notice,
  });

  final CustomerCard card;
  final int quantity;

  /// How many free drinks to redeem (1 to as many as they have).
  final int redeemCount;

  /// Most drinks this scan can stamp: the per-scan limit, or what's left
  /// of today's cap if that's lower. 0 = cap reached for today.
  final int maxQuantity;

  /// Adding stamps or redeeming is in progress.
  final bool isSaving;
  final String? error;

  /// Good news to show, e.g. "Free drink redeemed."
  final String? notice;

  /// A copy with some fields changed. [error] and [notice] are cleared
  /// unless given, so old messages don't hang around.
  CustomerFound copyWith({
    CustomerCard? card,
    int? quantity,
    int? redeemCount,
    bool? isSaving,
    String? error,
    String? notice,
  }) => CustomerFound(
    card: card ?? this.card,
    quantity: quantity ?? this.quantity,
    redeemCount: redeemCount ?? this.redeemCount,
    maxQuantity: maxQuantity,
    isSaving: isSaving ?? this.isSaving,
    error: error,
    notice: notice,
  );
}

class StampsAdded extends ScanState {
  const StampsAdded({
    required this.card,
    required this.added,
    required this.newCount,
    this.synced = true,
  });

  final CustomerCard card;
  final int added;
  final int newCount;

  /// False: saved on this tablet only; it syncs when the wifi is back.
  final bool synced;
}

/// The till's logic, kept out of the screen so it's easy to follow and
/// to test. autoDispose: leaving the scanner forgets the customer.
final scanControllerProvider =
    NotifierProvider.autoDispose<ScanController, ScanState>(ScanController.new);

class ScanController extends Notifier<ScanState> {
  @override
  ScanState build() => const Scanning();

  LoyaltyRules get _rules => ref.read(cafeConfigProvider).loyalty;

  /// From the camera: the raw text inside a QR code.
  Future<void> qrScanned(String raw) async {
    // Ignore the camera while we're already busy with a customer.
    if (state is! Scanning) return;
    final code = CustomerCode.fromQrData(raw);
    if (code == null) {
      state = const Scanning(message: "That QR code isn't a loyalty code.");
      return;
    }
    await _lookUp(code);
  }

  /// From the "type the code" field.
  Future<void> codeTyped(String input) async {
    if (state is! Scanning) return;
    final code = CustomerCode.normalize(input);
    if (code == null) {
      state = const Scanning(
        message: 'Codes are 8 letters and numbers, like K7QM-3XRA.',
      );
      return;
    }
    await _lookUp(code);
  }

  Future<void> _lookUp(String code) async {
    state = const LookingUp();
    final result = await ref
        .read(loyaltyRepositoryProvider)
        .lookUpCustomer(code);
    state = result.fold(
      onSuccess: _showCustomer,
      onFailure: (error) => Scanning(message: error.message),
    );
  }

  /// The customer card for [card], with the drinks picker reset to 1.
  CustomerFound _showCustomer(CustomerCard card, {String? notice}) {
    final max = _rules.maxForScan(card.stampsToday);
    return CustomerFound(
      card: card,
      quantity: max == 0 ? 0 : 1, // most orders are one drink
      maxQuantity: max,
      notice: notice,
    );
  }

  void setQuantity(int quantity) {
    final current = state;
    if (current is! CustomerFound || current.isSaving) return;
    if (quantity < 1 || quantity > current.maxQuantity) return;
    state = current.copyWith(quantity: quantity);
  }

  Future<void> addStamps() async {
    final current = state;
    if (current is! CustomerFound || current.isSaving) return;
    if (current.quantity < 1) return;

    state = current.copyWith(isSaving: true);
    final result = await ref
        .read(loyaltyRepositoryProvider)
        .issueStamps(customerUid: current.card.uid, quantity: current.quantity);
    state = result.fold(
      onSuccess: (saved) => StampsAdded(
        card: current.card,
        added: current.quantity,
        // Worked out here rather than read back, so it's right offline.
        newCount: current.card.stampCount + current.quantity,
        synced: saved.synced,
      ),
      onFailure: (error) => current.copyWith(error: error.message),
    );
  }

  /// How many free drinks to redeem: 1 to as many as the customer has.
  void setRedeemCount(int count) {
    final current = state;
    if (current is! CustomerFound || current.isSaving) return;
    final available = _rules.rewardsAvailable(current.card.stampCount);
    if (count < 1 || count > available) return;
    state = current.copyWith(redeemCount: count);
  }

  /// Redeems the chosen number of free drinks, then stays on the
  /// customer's card (updated), so staff can redeem more or add stamps
  /// for paid drinks.
  Future<void> redeemReward() async {
    final current = state;
    if (current is! CustomerFound || current.isSaving) return;
    final count = current.redeemCount;
    if (count > _rules.rewardsAvailable(current.card.stampCount)) return;

    state = current.copyWith(isSaving: true);
    final result = await ref
        .read(loyaltyRepositoryProvider)
        .redeemReward(customerUid: current.card.uid, count: count);
    state = result.fold(
      onSuccess: (saved) {
        final what = count == 1
            ? 'Free drink redeemed'
            : '$count free drinks redeemed';
        return current.copyWith(
          // Worked out here rather than read back, so it's right offline.
          card: current.card.copyWith(
            stampCount:
                current.card.stampCount - count * _rules.stampsPerReward,
          ),
          redeemCount: 1,
          isSaving: false,
          notice: saved.synced
              ? '$what.'
              : '$what (saved on this tablet, will sync).',
        );
      },
      onFailure: (error) =>
          current.copyWith(isSaving: false, error: error.message),
    );
  }

  /// From "stamps added": back to that customer's card, e.g. to redeem
  /// the free drink they just earned.
  void continueWithCustomer() {
    final current = state;
    if (current is! StampsAdded) return;
    state = _showCustomer(
      current.card.copyWith(
        stampCount: current.newCount,
        stampsToday: current.card.stampsToday + current.added,
      ),
    );
  }

  /// "Next customer" / "Cancel": back to the camera.
  void reset() => state = const Scanning();
}
