import '../domain/auth_user.dart';

/// Email/password authentication contract (SF-009, `ARCHITECTURE.md`).
///
/// Every failure is thrown as an [AuthException] whose message is safe to
/// show. Widgets never call this directly: they go through `AuthController`.
abstract interface class AuthRepository {
  /// Emits the signed-in account, or null when signed out. Emits the current
  /// value first.
  Stream<AuthUser?> watchAuthState();

  /// Creates the Firebase account and its empty `users/{uid}` profile,
  /// `settings/main` (defaults) and `plannerState/current` (revisions 0).
  Future<AuthUser> register({
    required String fullName,
    required String email,
    required String password,
  });

  Future<AuthUser> login({required String email, required String password});

  Future<void> logout();

  /// Creates whichever of the profile, settings and planner-state documents
  /// are missing, and never overwrites an existing one. Safe to call any
  /// number of times (retry after a failed registration, every sign-in).
  /// Writes no academic data: a new account starts empty.
  Future<void> ensureAccountInitialized(AuthUser user);
}
