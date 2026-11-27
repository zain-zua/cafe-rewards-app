// Tests for the owner's numbers: adding up a day's ledger entries, and
// reading them from (fake, in-memory) Firestore.

import 'package:cafe_loyalty_app/core/cafe_config.dart';
import 'package:cafe_loyalty_app/core/result.dart';
import 'package:cafe_loyalty_app/models/ledger_entry.dart';
import 'package:cafe_loyalty_app/services/owner_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerEntry entry(
  String customer,
  int quantity, {
  String type = 'stamp',
  DateTime? at,
}) => LedgerEntry(
  id: '$customer-$quantity-$at',
  customerUid: customer,
  type: type,
  quantity: quantity,
  createdAt: at,
);

void main() {
  const rules = LoyaltyRules();

  group('summarise', () {
    test('adds up stamps, free drinks and customers', () {
      final stats = FirebaseOwnerRepository.summarise('2026-11-25', [
        entry('alice', 2),
        entry('alice', 1),
        entry('bob', 5),
        entry('bob', -16, type: 'redeem'), // 2 free drinks
        entry('cara', -8, type: 'redeem'), // 1 free drink
      ], rules);

      expect(stats.stampsGiven, 8);
      expect(stats.freeDrinksRedeemed, 3);
      expect(stats.customersServed, 3);
    });

    test('latest: newest first, still-syncing entries on top, at most 8', () {
      final entries = [
        for (var m = 0; m < 10; m++)
          entry('c$m', 1, at: DateTime(2026, 11, 25, 9, m)),
        entry('new', 1), // no server time yet
      ];
      final stats = FirebaseOwnerRepository.summarise('d', entries, rules);

      expect(stats.latest, hasLength(8));
      expect(stats.latest.first.customerUid, 'new');
      expect(stats.latest[1].customerUid, 'c9');
    });

    test('an empty day is all zeros', () {
      final stats = FirebaseOwnerRepository.summarise('d', const [], rules);
      expect(stats.stampsGiven, 0);
      expect(stats.customersServed, 0);
      expect(stats.latest, isEmpty);
    });
  });

  group('with Firestore', () {
    late FakeFirebaseFirestore firestore;

    FirebaseOwnerRepository repo() => FirebaseOwnerRepository(
      rules: rules,
      firestore: firestore,
      // 12:00 UTC on 25 Nov 2026 = 12:00 in the UK (winter).
      clock: () => DateTime.utc(2026, 11, 25, 12),
    );

    setUp(() async {
      firestore = FakeFirebaseFirestore();
      Future<void> add(
        String day,
        String uid,
        int q, [
        String type = 'stamp',
      ]) => firestore.collection('stampLedger').add({
        'uid': uid,
        'type': type,
        'quantity': q,
        'day': day,
        'createdAt': Timestamp.fromDate(DateTime.utc(2026, 11, 25, 11)),
      });
      await add('2026-11-25', 'alice', 3);
      await add('2026-11-25', 'bob', -8, 'redeem');
      await add('2026-11-24', 'alice', 5); // yesterday: not counted
    });

    test('watchToday only counts today (UK)', () async {
      final stats = await repo().watchToday().first;

      expect(stats.day, '2026-11-25');
      expect(stats.stampsGiven, 3);
      expect(stats.freeDrinksRedeemed, 1);
      expect(stats.customersServed, 2);
    });

    test('countCustomers counts customer accounts only', () async {
      await firestore.doc('users/alice').set({'role': 'customer'});
      await firestore.doc('users/bob').set({'role': 'customer'});
      await firestore.doc('users/till').set({'role': 'staff'});

      final result = await repo().countCustomers();

      expect(result.fold(onSuccess: (n) => n, onFailure: (e) => fail('$e')), 2);
      expect(result, isA<Success<int>>());
    });
  });
}
