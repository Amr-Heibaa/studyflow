import '../domain/auth_user.dart';

/// The sign-in actions the app needs.
abstract interface class AuthRepository {
  /// Watches who is signed in.
  Stream<AuthUser?> watchAuthState();

  /// Creates a new account.
  Future<AuthUser> register({
    required String fullName,
    required String email,
    required String password,
  });

  /// Signs the student in.
  Future<AuthUser> login({required String email, required String password});

  /// Signs the student out.
  Future<void> logout();

  /// Creates the student's starting data if it is missing.
  Future<void> ensureAccountInitialized(AuthUser user);
}
