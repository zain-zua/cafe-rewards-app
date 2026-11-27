import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/today_stats.dart';
import '../services/owner_repository.dart';
import 'cafe_config_provider.dart';

/// The one place `FirebaseOwnerRepository` is constructed. Tests override
/// it with a fake.
final ownerRepositoryProvider = Provider<OwnerRepository>((ref) {
  return FirebaseOwnerRepository(rules: ref.watch(cafeConfigProvider).loyalty);
});

/// Today's numbers, live, while the dashboard is open.
final todayStatsProvider = StreamProvider.autoDispose<TodayStats>((ref) {
  return ref.watch(ownerRepositoryProvider).watchToday();
});

/// Total customer accounts (fetched when the dashboard opens).
final customerCountProvider = FutureProvider.autoDispose<int>((ref) async {
  final result = await ref.watch(ownerRepositoryProvider).countCustomers();
  return result.fold(
    onSuccess: (count) => count,
    onFailure: (error) => throw error,
  );
});
