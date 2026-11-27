import 'bootstrap.dart';
import 'core/cafe_config.dart';
import 'firebase_options_prod.dart';

/// Prod flavor: the "prod" Firebase project with the demo café, used for
/// the demo and pitches. `flutter run --flavor prod -t lib/main_prod.dart`.
/// A real café client gets its own entrypoint like this one.
Future<void> main() => bootstrap(
  firebaseOptions: DefaultFirebaseOptions.currentPlatform,
  cafeConfig: demoCafeConfig,
);
