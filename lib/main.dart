import 'main_dev.dart' as dev_entrypoint;

/// Default entrypoint, equivalent to running with `-t lib/main_dev.dart`.
/// Exists so plain `flutter run` / an IDE's default "run" button work
/// without extra configuration. Use `-t lib/main_prod.dart` (with
/// `--flavor prod` on Android) to run against the production Firebase
/// project instead — see main_dev.dart / main_prod.dart.
Future<void> main() => dev_entrypoint.main();
