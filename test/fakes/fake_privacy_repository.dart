import 'package:cafe_loyalty_app/core/result.dart';
import 'package:cafe_loyalty_app/services/privacy_repository.dart';

/// A [PrivacyRepository] for tests: a fixed export, and a pretend account
/// deletion that accepts [correctPassword] and then calls [onDeleted]
/// (tests use it to sign the fake user out, as the real deletion does).
class FakePrivacyRepository implements PrivacyRepository {
  FakePrivacyRepository({
    this.export = '{"profile": {"name": "Alice"}}',
    this.signsInWithPassword = true,
    this.correctPassword = 'secret123',
    this.onDeleted,
  });

  final String export;
  final String correctPassword;
  void Function()? onDeleted;

  @override
  final bool signsInWithPassword;

  /// How many times the account was deleted.
  int deletions = 0;

  @override
  Future<Result<String>> exportMyData() async => Success(export);

  @override
  Future<Result<void>> deleteMyAccount({String? password}) async {
    if (signsInWithPassword && password != correctPassword) {
      return const Failure(AppException("That password isn't right."));
    }
    deletions++;
    onDeleted?.call();
    return const Success(null);
  }
}
