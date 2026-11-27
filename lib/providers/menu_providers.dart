import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/menu.dart';
import '../services/menu_repository.dart';

/// The one place `FirebaseMenuRepository` is constructed. Tests override
/// it with a fake.
final menuRepositoryProvider = Provider<MenuRepository>((ref) {
  return FirebaseMenuRepository();
});

/// The whole menu, live (customers' Menu tab and the owner's editor).
final menuProvider = StreamProvider.autoDispose<Menu>((ref) {
  return ref.watch(menuRepositoryProvider).watchMenu();
});
