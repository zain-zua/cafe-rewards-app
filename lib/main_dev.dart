import 'bootstrap.dart';
import 'core/cafe_config.dart';
import 'firebase_options_dev.dart';

/// Dev flavor: the "dev" Firebase project with the demo café.
/// `flutter run --flavor dev -t lib/main_dev.dart` (Android); plain
/// `flutter run` also lands here via lib/main.dart.
Future<void> main() => bootstrap(
  firebaseOptions: DefaultFirebaseOptions.currentPlatform,
  cafeConfig: demoCafeConfig,
);
