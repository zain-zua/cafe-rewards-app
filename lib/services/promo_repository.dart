import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants.dart';
import '../core/offline_write.dart';
import '../core/result.dart';
import '../models/promo.dart';

/// Offers: customers read them, the owner writes them (firestore.rules
/// allow writes from the owner only, and check every field).
abstract interface class PromoRepository {
  /// Every offer (switched off and ended ones too), live.
  Stream<List<Promo>> watchPromos();

  /// Adds [promo] (when its id is empty) or saves changes to it.
  Future<Result<void>> savePromo(Promo promo);

  Future<Result<void>> deletePromo(String promoId);
}

class FirebasePromoRepository implements PromoRepository {
  FirebasePromoRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _promos =>
      _firestore.collection(FirestoreCollections.promos);

  @override
  Stream<List<Promo>> watchPromos() => _promos.snapshots().map(
    (snapshot) => [
      for (final doc in snapshot.docs)
        Promo(
          id: doc.id,
          title: doc.data()['title'] as String? ?? '',
          description: doc.data()['description'] as String? ?? '',
          active: doc.data()['active'] as bool? ?? false,
          endsOn: doc.data()['endsOn'] as String?,
        ),
    ]..sort(byEndDateThenTitle),
  );

  /// Soonest-ending first (they need seeing first), then open-ended ones,
  /// each by title. Public so the fake and tests sort the same way.
  static int byEndDateThenTitle(Promo a, Promo b) {
    final ae = a.endsOn, be = b.endsOn;
    if (ae != be) {
      if (ae == null) return 1;
      if (be == null) return -1;
      return ae.compareTo(be);
    }
    return a.title.compareTo(b.title);
  }

  @override
  Future<Result<void>> savePromo(Promo promo) => _write(() {
    final ref = promo.id.isEmpty ? _promos.doc() : _promos.doc(promo.id);
    return ref.set({
      'title': promo.title.trim(),
      'description': promo.description.trim(),
      'active': promo.active,
      'endsOn': ?promo.endsOn,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  });

  @override
  Future<Result<void>> deletePromo(String promoId) =>
      _write(() => _promos.doc(promoId).delete());

  /// Offline the write is queued on the device instead of waited for.
  Future<Result<void>> _write(Future<void> Function() write) async {
    try {
      await commitOrQueue(write());
      return const Success(null);
    } on FirebaseException catch (e) {
      return Failure(
        AppException(
          e.code == 'permission-denied'
              ? 'Only the owner account can change offers.'
              : "Couldn't save the offer. Please try again.",
          code: e.code,
        ),
      );
    } catch (_) {
      return const Failure(
        AppException("Couldn't save the offer. Please try again."),
      );
    }
  }
}
