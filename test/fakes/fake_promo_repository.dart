import 'dart:async';

import 'package:cafe_loyalty_app/core/result.dart';
import 'package:cafe_loyalty_app/models/promo.dart';
import 'package:cafe_loyalty_app/services/promo_repository.dart';

/// An in-memory [PromoRepository] for tests: edits update [promos] and the
/// live stream at once.
class FakePromoRepository implements PromoRepository {
  FakePromoRepository([List<Promo> promos = const []])
    : _promos = [...promos]..sort(FirebasePromoRepository.byEndDateThenTitle);

  List<Promo> _promos;
  final _changes = StreamController<List<Promo>>.broadcast();
  var _nextId = 1;

  List<Promo> get promos => _promos;

  void _set(List<Promo> promos) {
    _promos = [...promos]..sort(FirebasePromoRepository.byEndDateThenTitle);
    _changes.add(_promos);
  }

  @override
  Stream<List<Promo>> watchPromos() async* {
    yield _promos;
    yield* _changes.stream;
  }

  @override
  Future<Result<void>> savePromo(Promo promo) async {
    final saved = promo.id.isEmpty
        ? Promo(
            id: 'offer${_nextId++}',
            title: promo.title.trim(),
            description: promo.description.trim(),
            active: promo.active,
            endsOn: promo.endsOn,
          )
        : promo;
    _set([
      for (final p in _promos)
        if (p.id != saved.id) p,
      saved,
    ]);
    return const Success(null);
  }

  @override
  Future<Result<void>> deletePromo(String promoId) async {
    _set([
      for (final p in _promos)
        if (p.id != promoId) p,
    ]);
    return const Success(null);
  }
}
