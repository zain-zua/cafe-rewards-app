import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_user.dart';
import '../services/auth_repository.dart';

/// The concrete repository implementation — the one place
/// `FirebaseAuthRepository()` gets constructed. Override this in tests
/// with a fake `AuthRepository`; nothing else needs to change.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return FirebaseAuthRepository();
});

/// Who's signed in, and their role — the single source of truth
/// `router.dart` reads to decide redirects, and screens watch to show
/// loading/error/data state around auth.
final authStateProvider = StreamProvider<AppUser?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});
