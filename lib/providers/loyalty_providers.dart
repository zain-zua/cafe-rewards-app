import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/ledger_entry.dart';
import '../services/loyalty_repository.dart';
import 'auth_providers.dart';
import 'cafe_config_provider.dart';
import 'till_sync_provider.dart';

/// The one place `FirebaseLoyaltyRepository` is constructed, with this
/// café's loyalty rules, reporting offline saves to [tillSyncProvider].
/// Tests override it with a fake.
final loyaltyRepositoryProvider = Provider<LoyaltyRepository>((ref) {
  final sync = ref.read(tillSyncProvider.notifier);
  return FirebaseLoyaltyRepository(
    rules: ref.watch(cafeConfigProvider).loyalty,
    onQueued: sync.queued,
    onQueuedSynced: sync.synced,
    onQueuedRefused: sync.refused,
  );
});

/// Whether the till is in touch with the server. While watched (the
/// scanner is open), it also keeps the tablet's copy of customers fresh,
/// so scans can be looked up without wifi.
final tillOnlineProvider = StreamProvider.autoDispose<bool>((ref) {
  return ref.watch(loyaltyRepositoryProvider).watchTillConnection();
});

/// The signed-in customer's recent stamps, live (Rewards tab).
final myHistoryProvider = StreamProvider.autoDispose<List<LedgerEntry>>((ref) {
  final uid = ref.watch(authStateProvider.select((state) => state.value?.uid));
  if (uid == null) return Stream.value(const []);
  return ref.watch(loyaltyRepositoryProvider).watchHistory(uid);
});
