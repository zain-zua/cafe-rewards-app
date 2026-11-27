import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/uk_day.dart';
import '../models/promo.dart';
import '../services/promo_repository.dart';

/// The one place `FirebasePromoRepository` is constructed. Tests override
/// it with a fake.
final promoRepositoryProvider = Provider<PromoRepository>((ref) {
  return FirebasePromoRepository();
});

/// Every offer, live (the owner's Offers tab).
final promosProvider = StreamProvider.autoDispose<List<Promo>>((ref) {
  return ref.watch(promoRepositoryProvider).watchPromos();
});

/// Offers customers should see today (UK): switched on, not ended.
final livePromosProvider = Provider.autoDispose<List<Promo>>((ref) {
  final today = ukDay(DateTime.now());
  final all = ref.watch(promosProvider).value ?? const [];
  return [
    for (final promo in all)
      if (promo.isLiveOn(today)) promo,
  ];
});
