/// A typed result of an operation that can fail.
///
/// Repository methods return `Result<T>` instead of throwing raw Firebase
/// exceptions, so nothing above `services/` (providers, screens) needs to
/// know about `FirebaseAuthException`, `FirebaseException`, etc. — see
/// `AuthRepository` for the pattern in practice.
sealed class Result<T> {
  const Result();

  /// Runs [onSuccess] or [onFailure] depending on which case this is.
  R fold<R>({
    required R Function(T value) onSuccess,
    required R Function(AppException error) onFailure,
  }) {
    final self = this;
    return switch (self) {
      Success<T>() => onSuccess(self.value),
      Failure<T>() => onFailure(self.error),
    };
  }

  bool get isSuccess => this is Success<T>;
  bool get isFailure => this is Failure<T>;
}

class Success<T> extends Result<T> {
  const Success(this.value);
  final T value;
}

class Failure<T> extends Result<T> {
  const Failure(this.error);
  final AppException error;
}

/// A recognised, user-presentable failure.
///
/// Repository implementations catch raw platform/Firebase exceptions and
/// rethrow them wrapped as this, so [message] is always safe to show
/// directly in a screen (e.g. under a form field).
class AppException implements Exception {
  const AppException(this.message, {this.code});

  /// Short machine-readable identifier (e.g. Firebase's error code).
  /// Kept for logging — not meant for display.
  final String? code;

  /// Human-readable message, safe to show in the UI.
  final String message;

  @override
  String toString() => 'AppException(code: $code, message: $message)';
}
