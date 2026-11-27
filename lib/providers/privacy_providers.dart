import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/privacy_repository.dart';

/// The one place `FirebasePrivacyRepository` is constructed. Tests override
/// it with a fake.
final privacyRepositoryProvider = Provider<PrivacyRepository>((ref) {
  return FirebasePrivacyRepository();
});
