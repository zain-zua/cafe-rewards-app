/// One line of a customer's history: stamps given (or, from step 5, a
/// free drink redeemed). Read-only: entries are never changed.
///
/// Plain data: `LoyaltyRepository` builds it from Firestore, converting
/// Firestore's Timestamp into a [DateTime].
class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.type,
    required this.quantity,
    required this.createdAt,
    this.customerUid = '',
  });

  final String id;

  /// Whose card this entry is on (filled in for the owner's views).
  final String customerUid;

  /// 'stamp' for now; 'redeem' arrives with free drinks (step 5).
  final String type;

  /// Change in stamps: positive for stamps given.
  final int quantity;

  /// Null for a moment while a new entry is still syncing.
  final DateTime? createdAt;
}
