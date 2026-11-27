import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/cafe_config.dart';
import '../core/constants.dart';
import '../core/result.dart';
import '../core/uk_day.dart';
import '../models/ledger_entry.dart';
import '../models/today_stats.dart';

/// What the owner sees about the business. Reads only: the owner changes
/// stamps through the same till code as staff (LoyaltyRepository).
/// firestore.rules let staff and the owner read the ledger and customers.
abstract interface class OwnerRepository {
  /// Today's numbers (UK day), live as the till works.
  Stream<TodayStats> watchToday();

  /// How many customer accounts there are.
  Future<Result<int>> countCustomers();
}

class FirebaseOwnerRepository implements OwnerRepository {
  FirebaseOwnerRepository({
    required this.rules,
    FirebaseFirestore? firestore,
    DateTime Function()? clock,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _clock = clock ?? DateTime.now;

  final LoyaltyRules rules;
  final FirebaseFirestore _firestore;
  final DateTime Function() _clock;

  /// How many recent entries the dashboard lists.
  static const latestCount = 8;

  @override
  Stream<TodayStats> watchToday() {
    final day = ukDay(_clock());
    // One read per entry today (a few hundred at most for a café), then
    // only changes: cheap on the free plan.
    return _firestore
        .collection(FirestoreCollections.stampLedger)
        .where('day', isEqualTo: day)
        .snapshots()
        .map((snapshot) => summarise(day, snapshot.docs.map(_entry), rules));
  }

  static LedgerEntry _entry(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    return LedgerEntry(
      id: doc.id,
      customerUid: data['uid'] as String? ?? '',
      type: data['type'] as String? ?? 'stamp',
      quantity: data['quantity'] as int? ?? 0,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  /// Adds up one day's entries. Public and pure, so it's easy to test.
  static TodayStats summarise(
    String day,
    Iterable<LedgerEntry> entries,
    LoyaltyRules rules,
  ) {
    var stamps = 0;
    var freeDrinks = 0;
    final customers = <String>{};
    for (final entry in entries) {
      customers.add(entry.customerUid);
      if (entry.type == 'redeem') {
        freeDrinks += -entry.quantity ~/ rules.stampsPerReward;
      } else {
        stamps += entry.quantity;
      }
    }
    // Newest first; an entry still syncing (no server time yet) counts as
    // the newest of all.
    final latest = entries.toList()
      ..sort((a, b) {
        final at = a.createdAt, bt = b.createdAt;
        if (at == null) return -1;
        if (bt == null) return 1;
        return bt.compareTo(at);
      });
    return TodayStats(
      day: day,
      stampsGiven: stamps,
      freeDrinksRedeemed: freeDrinks,
      customersServed: customers.length,
      latest: latest.take(latestCount).toList(),
    );
  }

  @override
  Future<Result<int>> countCustomers() async {
    try {
      // A count query: Firestore counts on the server and charges about
      // one read per 1,000 accounts, instead of reading every account.
      final snapshot = await _firestore
          .collection(FirestoreCollections.users)
          .where('role', isEqualTo: 'customer')
          .count()
          .get();
      return Success(snapshot.count ?? 0);
    } catch (_) {
      return const Failure(AppException("Couldn't count customers."));
    }
  }
}
