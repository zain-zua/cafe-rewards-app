import 'package:cafe_loyalty_app/core/result.dart';
import 'package:cafe_loyalty_app/models/customer_card.dart';
import 'package:cafe_loyalty_app/models/ledger_entry.dart';
import 'package:cafe_loyalty_app/services/loyalty_repository.dart';

/// A [LoyaltyRepository] for tests: customers by code in memory, and a
/// record of every stamp issued and free drink redeemed.
class FakeLoyaltyRepository implements LoyaltyRepository {
  FakeLoyaltyRepository([this.customersByCode = const {}]);

  final Map<String, CustomerCard> customersByCode;

  /// Pretend the wifi is down: saves are "queued" (synced: false) and the
  /// till reports being offline.
  bool offline = false;

  /// (customer uid, quantity) for each issueStamps call that succeeded.
  final issued = <(String, int)>[];

  /// If set, the next issueStamps call fails with this message.
  String? failNextIssueWith;

  @override
  Future<Result<CustomerCard>> lookUpCustomer(String code) async {
    final card = customersByCode[code];
    return card == null
        ? const Failure(
            AppException('No customer has that code.', code: 'not-found'),
          )
        : Success(card);
  }

  @override
  Future<Result<SaveResult>> issueStamps({
    required String customerUid,
    required int quantity,
  }) async {
    final error = failNextIssueWith;
    if (error != null) {
      failNextIssueWith = null;
      return Failure(AppException(error));
    }
    issued.add((customerUid, quantity));
    _stamps[customerUid] = _stampsOf(customerUid) + quantity;
    return Success(SaveResult(synced: !offline));
  }

  /// Current stamp counts, starting from the cards and changing as stamps
  /// are added or drinks redeemed.
  final _stamps = <String, int>{};

  int _stampsOf(String uid) =>
      _stamps[uid] ??
      customersByCode.values.firstWhere((c) => c.uid == uid).stampCount;

  /// (customer uid, free drinks) for each redeemReward call that succeeded.
  final redeemed = <(String, int)>[];

  @override
  Future<Result<SaveResult>> redeemReward({
    required String customerUid,
    int count = 1,
  }) async {
    final before = _stampsOf(customerUid);
    if (before < 8 * count) {
      return const Failure(
        AppException('No free drink to redeem yet.', code: 'not-enough-stamps'),
      );
    }
    redeemed.add((customerUid, count));
    _stamps[customerUid] = before - 8 * count;
    return Success(SaveResult(synced: !offline));
  }

  @override
  Stream<bool> watchTillConnection() => Stream.value(!offline);

  /// What watchHistory returns, newest first.
  List<LedgerEntry> history = const [];

  @override
  Stream<List<LedgerEntry>> watchHistory(
    String customerUid, {
    int limit = 20,
  }) => Stream.value(history);
}
