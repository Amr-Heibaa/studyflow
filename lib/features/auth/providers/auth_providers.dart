import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../data/auth_repository.dart';
import '../data/firebase_auth_repository.dart';
import '../domain/auth_user.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// The app's [AuthRepository]. Tests override it with a fake.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(
    auth: ref.watch(firebaseAuthProvider),
    firestore: ref.watch(firestoreProvider),
  ),
);

/// Firebase auth state as a stream: null when signed out.
final authStateProvider = StreamProvider<AuthUser?>(
  (ref) => ref.watch(authRepositoryProvider).watchAuthState(),
  retry: _noRetry,
);

/// UID of the signed-in student, or null.
///
/// **User-scoping rule (SF-009, SFP-48):** UI state (a synchronous `Notifier`)
/// and controllers must `ref.watch(currentUidProvider)`, so another account
/// starts from `build()`. That is **not** enough for a stream or future of
/// stored data: Riverpod copies the previous value into the rebuilt provider's
/// loading and error states. Expose such data through `watchAccountData`
/// (`lib/core/utils/account_data.dart`).
final currentUidProvider = Provider<String?>(
  (ref) => ref.watch(authStateProvider.select((s) => s.value?.uid)),
);

/// Ensures the signed-in account has its profile, settings and planner-state
/// documents (idempotent). The auth gate waits for it before opening the
/// shell, and shows a retry screen if it fails. Invalidate to retry.
final accountSetupProvider = FutureProvider.autoDispose.family<void, String>((
  ref,
  uid,
) async {
  final user = ref.read(authStateProvider).value;
  if (user == null || user.uid != uid) return;
  await ref.read(authRepositoryProvider).ensureAccountInitialized(user);
}, retry: _noRetry);

/// Runs login, registration and logout for the auth screens and exposes
/// their progress: `AsyncLoading` while running, `AsyncError` with an
/// [AuthException] (safe message) on failure.
final authControllerProvider =
    NotifierProvider.autoDispose<AuthController, AsyncValue<void>>(
      AuthController.new,
      retry: _noRetry,
    );

class AuthController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  AuthRepository get _repository => ref.read(authRepositoryProvider);

  Future<void> login({required String email, required String password}) =>
      _run(() => _repository.login(email: email, password: password));

  Future<void> register({
    required String fullName,
    required String email,
    required String password,
  }) => _run(
    () => _repository.register(
      fullName: fullName,
      email: email,
      password: password,
    ),
  );

  Future<void> logout() => _run(_repository.logout);

  /// Clears a shown error, e.g. when switching between login and register.
  void clearError() {
    if (state.hasError) state = const AsyncData(null);
  }

  Future<void> _run(Future<Object?> Function() action) async {
    if (state.isLoading) return;
    state = const AsyncLoading();
    try {
      await action();
      if (ref.mounted) state = const AsyncData(null);
    } on AuthException catch (e, st) {
      if (ref.mounted) state = AsyncError(e, st);
    } on Exception catch (_, st) {
      if (ref.mounted) {
        state = AsyncError(const AuthException(AuthErrorCode.unknown), st);
      }
    }
  }
}

/// Safe message for an error held by [authControllerProvider].
String authErrorMessage(Object error) => error is AuthException
    ? error.message
    : const AuthException(AuthErrorCode.unknown).message;
