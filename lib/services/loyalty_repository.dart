import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/cafe_config.dart';
import '../core/constants.dart';
import '../core/offline_write.dart';
import '../core/result.dart';
import '../core/uk_day.dart';
import '../models/customer_card.dart';
import '../models/ledger_entry.dart';

/// What happened to a stamp or redeem the till just wrote.
class SaveResult {
  const SaveResult({required this.synced});

  /// True: the server has it. False: saved on this device only (no
  /// connection); Firestore sends it when the wifi is back, and the
  /// server's rules check it then.
  final bool synced;
}

/// The till's side of the stamp card: find a customer from their code,
/// give them stamps, redeem free drinks. There's no server code (free
/// Spark plan), so every write here is checked by firestore.rules; this
/// class just writes exactly the batches those rules expect.
///
/// Works offline: Firestore keeps a copy of customers on the tablet
/// (see [watchTillConnection]) and queues writes until it reconnects.
abstract interface class LoyaltyRepository {
  /// Finds the customer whose code was scanned or typed in.
  Future<Result<CustomerCard>> lookUpCustomer(String code);

  /// Gives [customerUid] [quantity] stamps (1 to the café's per-scan
  /// maximum).
  Future<Result<SaveResult>> issueStamps({
    required String customerUid,
    required int quantity,
  });

  /// Redeems [count] free drinks for [customerUid]: takes [count] rewards'
  /// worth of stamps (leftovers carry over).
  Future<Result<SaveResult>> redeemReward({
    required String customerUid,
    int count = 1,
  });

  /// While listened to, keeps this tablet's copy of every customer (codes
  /// and stamp counts) up to date, so lookups work without wifi. Emits
  /// whether the tablet is currently in touch with the server.
  Stream<bool> watchTillConnection();

  /// A customer's most recent ledger entries, newest first, live.
  /// Customers may read only their own (firestore.rules).
  Stream<List<LedgerEntry>> watchHistory(String customerUid, {int limit});
}

class FirebaseLoyaltyRepository implements LoyaltyRepository {
  FirebaseLoyaltyRepository({
    required this.rules,
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    DateTime Function()? clock,
    this.onQueued,
    this.onQueuedSynced,
    this.onQueuedRefused,
    this.syncWait = const Duration(seconds: 4),
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance,
       _clock = clock ?? DateTime.now;

  final LoyaltyRules rules;
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  /// "Now", swappable so tests can pick the day.
  final DateTime Function() _clock;

  /// How long to wait for the server before calling a write "queued".
  final Duration syncWait;

  /// A write was saved on the device only and is waiting to sync.
  final void Function()? onQueued;

  /// A queued write reached the server and was accepted.
  final void Function()? onQueuedSynced;

  /// A queued write reached the server and was refused; [message] says
  /// what to tell staff.
  final void Function(String message)? onQueuedRefused;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _firestore.collection(FirestoreCollections.users).doc(uid);

  DocumentReference<Map<String, dynamic>> _dayDoc(String uid, String day) =>
      _userDoc(uid).collection(FirestoreCollections.days).doc(day);

  @override
  Future<Result<CustomerCard>> lookUpCustomer(String code) async {
    try {
      // Online: from the server. Offline: from the tablet's copy.
      final codeSnap = await _firestore
          .collection(FirestoreCollections.customerCodes)
          .doc(code)
          .get();
      final uid = codeSnap.data()?['uid'] as String?;
      if (uid == null) return _notFound;

      final profile = (await _userDoc(uid).get()).data();
      if (profile == null || profile['role'] != 'customer') return _notFound;

      return Success(
        CustomerCard(
          uid: uid,
          name: profile['name'] as String? ?? '',
          stampCount: profile['stampCount'] as int? ?? 0,
          stampsToday: await _stampsToday(uid) ?? 0,
        ),
      );
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable') {
        return const Failure(
          AppException(
            "This tablet is offline and hasn't seen this customer yet. "
            'Try again when the wifi is back.',
            code: 'unavailable',
          ),
        );
      }
      return Failure(_messageFor(e));
    } catch (_) {
      return const Failure(
        AppException("Couldn't look up that code. Please try again."),
      );
    }
  }

  static const _notFound = Failure<CustomerCard>(
    AppException('No customer has that code.', code: 'not-found'),
  );

  /// Stamps given today, or null if that can't be known right now
  /// (offline, and this tablet has no copy of today's counter).
  Future<int?> _stampsToday(String uid) async {
    try {
      final day = (await _dayDoc(uid, ukDay(_clock())).get()).data();
      return day?['stamps'] as int? ?? 0;
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable') return null;
      rethrow;
    }
  }

  @override
  Future<Result<SaveResult>> issueStamps({
    required String customerUid,
    required int quantity,
  }) async {
    final staffUid = _auth.currentUser?.uid;
    if (staffUid == null) {
      return const Failure(AppException('Please sign in again.'));
    }
    if (quantity < 1 || quantity > rules.maxStampsPerScan) {
      return Failure(
        AppException(
          'Choose 1 to ${rules.maxStampsPerScan} drinks.',
          code: 'bad-quantity',
        ),
      );
    }

    final now = _clock();
    final day = ukDay(now);
    try {
      // If the café has a daily limit, check it first so staff get a
      // clear message (skipped if offline and unknown: the rules check it
      // again on the server when it syncs).
      if (rules.dailyStampCap != null) {
        final today = await _stampsToday(customerUid);
        final left = today == null ? null : rules.stampsLeftToday(today);
        if (left != null && quantity > left) {
          return Failure(
            AppException(
              left <= 0
                  ? 'Daily limit reached (${rules.dailyStampCap} stamps today).'
                  : 'Only $left more ${left == 1 ? 'stamp' : 'stamps'} '
                        'allowed today.',
              code: 'daily-cap',
            ),
          );
        }
      }

      // One scan = one batch: ledger entry (new random id, so it can't
      // count twice), the profile's stamp count, and today's counter.
      final ledger = _firestore
          .collection(FirestoreCollections.stampLedger)
          .doc();
      final batch = _firestore.batch()
        ..set(ledger, {
          'uid': customerUid,
          'type': 'stamp',
          'quantity': quantity,
          'day': day,
          'staffUid': staffUid,
          'scannedAt': Timestamp.fromDate(now),
          'createdAt': FieldValue.serverTimestamp(),
        })
        ..update(_userDoc(customerUid), {
          'stampCount': FieldValue.increment(quantity),
          'lastLedgerId': ledger.id,
        })
        ..set(_dayDoc(customerUid, day), {
          'stamps': FieldValue.increment(quantity),
        }, SetOptions(merge: true));
      return Success(
        await _send(
          batch,
          refusedMessage:
              "Stamps saved while offline couldn't be added when the tablet "
              'reconnected. Please check that customer\'s card.',
        ),
      );
    } on FirebaseException catch (e) {
      return Failure(_messageFor(e));
    } catch (_) {
      return const Failure(
        AppException("Couldn't add stamps. Please try again."),
      );
    }
  }

  @override
  Future<Result<SaveResult>> redeemReward({
    required String customerUid,
    int count = 1,
  }) async {
    final staffUid = _auth.currentUser?.uid;
    if (staffUid == null) {
      return const Failure(AppException('Please sign in again.'));
    }
    if (count < 1) {
      return const Failure(
        AppException('Choose at least 1 free drink.', code: 'bad-quantity'),
      );
    }

    final now = _clock();
    final stampsTaken = count * rules.stampsPerReward;
    try {
      // Check first for a clear message, from the tablet's copy if offline
      // (the rules check it again on the server).
      final stampsBefore = await _stampCountOrNull(customerUid);
      if (stampsBefore != null) {
        final available = rules.rewardsAvailable(stampsBefore);
        if (count > available) {
          return Failure(
            AppException(
              available == 0
                  ? 'No free drink to redeem yet.'
                  : 'Only $available free '
                        '${available == 1 ? 'drink' : 'drinks'} to redeem.',
              code: 'not-enough-stamps',
            ),
          );
        }
      }

      // One redeem = one batch: a 'redeem' ledger entry and the profile's
      // stamp count going down by exactly [count] rewards.
      final ledger = _firestore
          .collection(FirestoreCollections.stampLedger)
          .doc();
      final batch = _firestore.batch()
        ..set(ledger, {
          'uid': customerUid,
          'type': 'redeem',
          'quantity': -stampsTaken,
          'day': ukDay(now),
          'staffUid': staffUid,
          'scannedAt': Timestamp.fromDate(now),
          'createdAt': FieldValue.serverTimestamp(),
        })
        ..update(_userDoc(customerUid), {
          'stampCount': FieldValue.increment(-stampsTaken),
          'lastLedgerId': ledger.id,
        });
      return Success(
        await _send(
          batch,
          refusedMessage:
              "A free drink redeemed while offline wasn't accepted when the "
              'tablet reconnected (not enough stamps). Please check that '
              "customer's card.",
        ),
      );
    } on FirebaseException catch (e) {
      return Failure(_messageFor(e));
    } catch (_) {
      return const Failure(
        AppException("Couldn't redeem the free drink. Please try again."),
      );
    }
  }

  Future<int?> _stampCountOrNull(String uid) async {
    try {
      final profile = (await _userDoc(uid).get()).data();
      return profile?['stampCount'] as int? ?? 0;
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable') return null;
      rethrow;
    }
  }

  /// Commits [batch], waiting only briefly for the server (see
  /// [commitOrQueue]); reports queued writes through the callbacks.
  Future<SaveResult> _send(
    WriteBatch batch, {
    required String refusedMessage,
  }) async {
    final synced = await commitOrQueue(
      batch.commit(),
      wait: syncWait,
      onLateSuccess: () => onQueuedSynced?.call(),
      onLateFailure: (_) => onQueuedRefused?.call(refusedMessage),
    );
    if (!synced) onQueued?.call();
    return SaveResult(synced: synced);
  }

  @override
  Stream<bool> watchTillConnection() {
    late final StreamController<bool> controller;
    final subscriptions = <StreamSubscription<Object?>>[];

    controller = StreamController<bool>(
      onListen: () {
        // Every customer's code, so a scan can be looked up offline.
        subscriptions.add(
          _firestore
              .collection(FirestoreCollections.customerCodes)
              .snapshots()
              .listen((_) {}, onError: (_) {}),
        );
        // Every customer's profile (name, stamps). Its metadata also says
        // whether this data came from the server or only from the cache.
        subscriptions.add(
          _firestore
              .collection(FirestoreCollections.users)
              .where('role', isEqualTo: 'customer')
              .snapshots(includeMetadataChanges: true)
              .listen(
                (snapshot) => controller.add(!snapshot.metadata.isFromCache),
                onError: (_) => controller.add(false),
              ),
        );
      },
      onCancel: () async {
        for (final subscription in subscriptions) {
          await subscription.cancel();
        }
      },
    );
    return controller.stream.distinct();
  }

  @override
  Stream<List<LedgerEntry>> watchHistory(String customerUid, {int limit = 20}) {
    return _firestore
        .collection(FirestoreCollections.stampLedger)
        .where('uid', isEqualTo: customerUid)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              LedgerEntry(
                id: doc.id,
                type: doc.data()['type'] as String? ?? 'stamp',
                quantity: doc.data()['quantity'] as int? ?? 0,
                createdAt: (doc.data()['createdAt'] as Timestamp?)?.toDate(),
              ),
          ],
        );
  }

  AppException _messageFor(FirebaseException e) => switch (e.code) {
    'permission-denied' => AppException(
      'Not allowed. Check this tablet is signed in as staff.',
      code: e.code,
    ),
    'unavailable' => AppException(
      'No connection. Check the wifi and try again.',
      code: e.code,
    ),
    _ => AppException('Something went wrong. Please try again.', code: e.code),
  };
}
