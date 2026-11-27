// Tests for FirebaseLoyaltyRepository with in-memory fake Firebase. The
// security side (who may write what) is tested against the real rules in
// firestore_tests/stamps.test.js; these check the app writes the right
// batch and gives staff clear messages.

import 'package:cafe_loyalty_app/core/cafe_config.dart';
import 'package:cafe_loyalty_app/core/result.dart';
import 'package:cafe_loyalty_app/services/loyalty_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

// 12:00 UTC on 1 July 2026 = 13:00 in the UK, same day.
final noon = DateTime.utc(2026, 7, 1, 12);
const today = '2026-07-01';

late FakeFirebaseFirestore firestore;

FirebaseLoyaltyRepository repo({LoyaltyRules rules = const LoyaltyRules()}) =>
    FirebaseLoyaltyRepository(
      rules: rules,
      auth: MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: 'till', email: 'till@example.com'),
      ),
      firestore: firestore,
      clock: () => noon,
    );

T valueOf<T>(Result<T> result) => result.fold(
  onSuccess: (v) => v,
  onFailure: (e) => fail('Unexpected failure: $e'),
);

String errorCode<T>(Result<T> result) => result.fold(
  onSuccess: (_) => fail('Expected a Failure'),
  onFailure: (e) => e.code ?? '',
);

void main() {
  setUp(() async {
    firestore = FakeFirebaseFirestore();
    await firestore.doc('users/alice').set({
      'email': 'alice@example.com',
      'role': 'customer',
      'stampCount': 3,
      'marketingOptIn': false,
      'name': 'Alice',
      'customerCode': 'K7QM3XRA',
    });
    await firestore.doc('customerCodes/K7QM3XRA').set({'uid': 'alice'});
    await firestore.doc('users/boss').set({'role': 'owner', 'stampCount': 0});
    await firestore.doc('customerCodes/H4ZP9WNE').set({'uid': 'boss'});
  });

  group('lookUpCustomer', () {
    test('finds the customer, their stamps and today\'s count', () async {
      await firestore.doc('users/alice/days/$today').set({'stamps': 2});

      final card = valueOf(await repo().lookUpCustomer('K7QM3XRA'));

      expect(card.uid, 'alice');
      expect(card.name, 'Alice');
      expect(card.stampCount, 3);
      expect(card.stampsToday, 2);
    });

    test('unknown code → not-found', () async {
      expect(errorCode(await repo().lookUpCustomer('ZZZZ2222')), 'not-found');
    });

    test('a staff/owner account is not treated as a customer', () async {
      expect(errorCode(await repo().lookUpCustomer('H4ZP9WNE')), 'not-found');
    });
  });

  group('issueStamps', () {
    test('writes the ledger entry, stamp count and day counter', () async {
      final saved = valueOf(
        await repo().issueStamps(customerUid: 'alice', quantity: 2),
      );

      expect(saved.synced, isTrue); // the (fake) server confirmed it
      final profile = (await firestore.doc('users/alice').get()).data()!;
      expect(profile['stampCount'], 5);
      final ledgerId = profile['lastLedgerId'] as String;
      final entry = (await firestore.doc('stampLedger/$ledgerId').get())
          .data()!;
      expect(entry['uid'], 'alice');
      expect(entry['type'], 'stamp');
      expect(entry['quantity'], 2);
      expect(entry['day'], today);
      expect(entry['staffUid'], 'till');
      final day = (await firestore.doc('users/alice/days/$today').get())
          .data()!;
      expect(day['stamps'], 2);
    });

    test('each scan gets its own ledger entry; counters add up', () async {
      await repo().issueStamps(customerUid: 'alice', quantity: 1);
      await repo().issueStamps(customerUid: 'alice', quantity: 2);

      final entries = await firestore.collection('stampLedger').get();
      expect(entries.docs, hasLength(2));
      final day = (await firestore.doc('users/alice/days/$today').get())
          .data()!;
      expect(day['stamps'], 3);
    });

    test('refuses 0 or more than 5 drinks', () async {
      for (final quantity in [0, 6]) {
        expect(
          errorCode(
            await repo().issueStamps(customerUid: 'alice', quantity: quantity),
          ),
          'bad-quantity',
        );
      }
    });

    test('no daily limit by default: a 6th stamp today is fine', () async {
      await firestore.doc('users/alice/days/$today').set({'stamps': 5});

      final result = await repo().issueStamps(
        customerUid: 'alice',
        quantity: 1,
      );

      expect(result.isSuccess, isTrue);
    });

    test('with a daily limit: clear message, nothing written', () async {
      await firestore.doc('users/alice/days/$today').set({'stamps': 4});

      final result = await repo(
        rules: const LoyaltyRules(dailyStampCap: 5),
      ).issueStamps(customerUid: 'alice', quantity: 2);

      expect(errorCode(result), 'daily-cap');
      expect(
        result.fold(onSuccess: (_) => '', onFailure: (e) => e.message),
        'Only 1 more stamp allowed today.',
      );
      expect((await firestore.collection('stampLedger').get()).docs, isEmpty);
    });
  });

  group('redeemReward', () {
    test('takes 8 stamps and writes a redeem entry', () async {
      await firestore.doc('users/alice').update({'stampCount': 11});

      final saved = valueOf(await repo().redeemReward(customerUid: 'alice'));

      expect(saved.synced, isTrue); // the (fake) server confirmed it
      final profile = (await firestore.doc('users/alice').get()).data()!;
      expect(profile['stampCount'], 3);
      final entry =
          (await firestore.doc('stampLedger/${profile['lastLedgerId']}').get())
              .data()!;
      expect(entry['type'], 'redeem');
      expect(entry['quantity'], -8);
      expect(entry['staffUid'], 'till');
    });

    test('two free drinks at once: 16 stamps, one entry', () async {
      await firestore.doc('users/alice').update({'stampCount': 19});

      final saved = valueOf(
        await repo().redeemReward(customerUid: 'alice', count: 2),
      );

      expect(saved.synced, isTrue); // the (fake) server confirmed it
      final entries = await firestore.collection('stampLedger').get();
      expect(entries.docs.single.data()['quantity'], -16);
      final profile = (await firestore.doc('users/alice').get()).data()!;
      expect(profile['stampCount'], 3);
    });

    test('more free drinks than they have → clear message', () async {
      await firestore.doc('users/alice').update({'stampCount': 19});

      final result = await repo().redeemReward(customerUid: 'alice', count: 3);

      expect(
        result.fold(onSuccess: (_) => '', onFailure: (e) => e.message),
        'Only 2 free drinks to redeem.',
      );
    });

    test('fewer than 8 stamps → clear message, nothing written', () async {
      final result = await repo().redeemReward(customerUid: 'alice'); // 3

      expect(errorCode(result), 'not-enough-stamps');
      expect((await firestore.collection('stampLedger').get()).docs, isEmpty);
    });
  });

  group('offline support', () {
    test(
      'watchTillConnection reports online when data is from the server',
      () async {
        // (The fake Firestore never pretends to be offline; the offline
        // behaviour itself is covered by offline_write_test.dart.)
        expect(await repo().watchTillConnection().first, isTrue);
      },
    );

    test('no daily limit: issuing stamps reads nothing first', () async {
      // Offline, an extra read of a never-seen counter would fail; with no
      // limit there is nothing to check, so none is made.
      await firestore.doc('users/alice/days/$today').set({'stamps': 50});
      final saved = valueOf(
        await repo().issueStamps(customerUid: 'alice', quantity: 5),
      );
      expect(saved.synced, isTrue);
    });
  });
}
