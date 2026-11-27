import 'dart:async';

import 'package:cafe_loyalty_app/core/result.dart';
import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:cafe_loyalty_app/services/auth_repository.dart';

/// An [AuthRepository] for tests: no Firebase, the test decides who is
/// signed in. Swapped in with `authRepositoryProvider.overrideWithValue`.
class FakeAuthRepository implements AuthRepository {
  /// With [stillLoading], auth state stays unresolved (like app start)
  /// until the test calls [emit].
  FakeAuthRepository({AppUser? signedInAs, this.stillLoading = false})
    : _current = signedInAs;

  final bool stillLoading;
  final _changes = StreamController<AppUser?>.broadcast();
  AppUser? _current;

  /// Pretends the signed-in user changed (sign-in, sign-out, or a role
  /// edited in the console).
  void emit(AppUser? user) {
    _current = user;
    _changes.add(user);
  }

  @override
  Stream<AppUser?> authStateChanges() async* {
    if (!stillLoading) yield _current;
    yield* _changes.stream;
  }

  @override
  Future<Result<AppUser>> signIn({
    required String email,
    required String password,
  }) async => const Failure(AppException('Not used in these tests'));

  @override
  Future<Result<AppUser>> signUp({
    required String name,
    required String email,
    required String password,
    required bool marketingOptIn,
  }) async => const Failure(AppException('Not used in these tests'));

  /// Emails the fake "sent" a reset link to, so tests can check it.
  final resetEmailsSent = <String>[];

  @override
  Future<Result<void>> sendPasswordResetEmail({required String email}) async {
    resetEmailsSent.add(email);
    return const Success(null);
  }

  /// How many times each verification call was made.
  int verificationEmailsSent = 0;
  int verificationChecks = 0;

  @override
  Future<Result<void>> resendVerificationEmail() async {
    verificationEmailsSent++;
    return const Success(null);
  }

  @override
  Future<void> refreshEmailVerified() async => verificationChecks++;

  /// Who "Continue with Google" signs in as; null means the user
  /// cancelled the Google window.
  AppUser? googleUser;

  @override
  Future<Result<AppUser>> signInWithGoogle() async {
    final user = googleUser;
    if (user == null) {
      return const Failure(AppException('Cancelled', code: 'cancelled'));
    }
    emit(user);
    return Success(user);
  }

  /// How many times a code had to be created for an older profile.
  int codesCreated = 0;

  @override
  Future<Result<String>> ensureCustomerCode() async {
    final user = _current;
    if (user == null) return const Failure(AppException('Signed out'));
    final existing = user.customerCode;
    if (existing != null) return Success(existing);
    // Like the real one: save a code, and the profile stream updates.
    codesCreated++;
    emit(user.withCustomerCode('H4ZP9WNE'));
    return const Success('H4ZP9WNE');
  }

  @override
  Future<Result<void>> updateMarketingOptIn(bool optIn) async {
    final user = _current;
    if (user == null) return const Failure(AppException('Signed out'));
    emit(
      AppUser(
        uid: user.uid,
        email: user.email,
        role: user.role,
        stampCount: user.stampCount,
        marketingOptIn: optIn,
        name: user.name,
        emailVerified: user.emailVerified,
        customerCode: user.customerCode,
      ),
    );
    return const Success(null);
  }

  @override
  Future<void> signOut() async => emit(null);
}

/// A test user with the given role (verified unless told otherwise).
AppUser testUser(UserRole role, {bool emailVerified = true}) => AppUser(
  uid: 'uid-${role.name}',
  email: '${role.name}@example.com',
  role: role,
  stampCount: 0,
  marketingOptIn: false,
  emailVerified: emailVerified,
);
