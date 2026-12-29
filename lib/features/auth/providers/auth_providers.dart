import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../data/auth_repository.dart';
import '../data/firebase_auth_repository.dart';
import '../domain/account_guard.dart';
import '../domain/auth_user.dart';

/// Turns off automatic retries.
Duration? _noRetry(int retryCount, Object error) => null;

/// Gives the app its auth repository.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(
    auth: ref.watch(firebaseAuthProvider),
    firestore: ref.watch(firestoreProvider),
  ),
);

/// Watches who is signed in.
final authStateProvider = StreamProvider<AuthUser?>(
  (ref) => ref.watch(authRepositoryProvider).watchAuthState(),
  retry: _noRetry,
);

/// The signed-in student's ID.
final currentUidProvider = Provider<String?>(
  (ref) => ref.watch(authStateProvider.select((s) => s.value?.uid)),
);

/// Makes sure the account has its starting data.
final accountSetupProvider = FutureProvider.autoDispose.family<void, String>((
  ref,
  uid,
) async {
  final user = ref.read(authStateProvider).value;
  if (user == null || user.uid != uid) return;
  await ref.read(authRepositoryProvider).ensureAccountInitialized(user);
}, retry: _noRetry);

/// Checks to run before the account changes.
final accountGuardsProvider = Provider<Set<AccountGuard>>((ref) => {});

/// The longest time those checks may take.
const accountGuardLimit = Duration(seconds: 10);

/// Gives the auth screens their controller.
final authControllerProvider =
    NotifierProvider.autoDispose<AuthController, AsyncValue<void>>(
      AuthController.new,
      retry: _noRetry,
    );

/// Runs login, register and logout.
class AuthController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  /// Logs the student in.
  Future<void> login({required String email, required String password}) =>
      _run((auth) => auth.login(email: email, password: password));

  /// Creates an account.
  Future<void> register({
    required String fullName,
    required String email,
    required String password,
  }) => _run(
    (auth) =>
        auth.register(fullName: fullName, email: email, password: password),
  );

  /// Logs the student out.
  Future<void> logout() => _run((auth) => auth.logout());

  /// Runs the account checks, then the action.
  Future<void> _changeAccount(
    Future<Object?> Function(AuthRepository auth) action,
  ) async {
    final auth = ref.read(authRepositoryProvider);
    final guards = [...ref.read(accountGuardsProvider)];
    final change = Object();
    try {
      try {
        await Future.wait([
          for (final guard in guards) guard.beforeAccountChange(change),
        ]).timeout(accountGuardLimit);
      } catch (error) {
        debugPrint('StudyFlow: account not protected (${error.runtimeType}).');
        throw const AuthException(AuthErrorCode.accountNotProtected);
      }
      await action(auth);
    } catch (_) {
      try {
        await Future.wait([
          for (final guard in guards) guard.accountChangeFailed(change),
        ]).timeout(accountGuardLimit);
      } catch (error) {
        debugPrint('StudyFlow: account not restored (${error.runtimeType}).');
        throw const AuthException(AuthErrorCode.remindersNotRestored);
      }
      rethrow;
    }
  }

  /// Clears the error on screen.
  void clearError() {
    if (state.hasError) state = const AsyncData(null);
  }

  /// Runs one action at a time and keeps its result.
  Future<void> _run(
    Future<Object?> Function(AuthRepository auth) action,
  ) async {
    if (state.isLoading) return;
    state = const AsyncLoading();
    try {
      await _changeAccount(action);
      if (ref.mounted) state = const AsyncData(null);
    } on AuthException catch (e, st) {
      if (ref.mounted) state = AsyncError(e, st);
    } catch (error, st) {
      debugPrint('StudyFlow: sign-in or logout failed (${error.runtimeType}).');
      if (ref.mounted) {
        state = AsyncError(const AuthException(AuthErrorCode.unknown), st);
      }
    }
  }
}

/// Gets the message to show for an error.
String authErrorMessage(Object error) => error is AuthException
    ? error.message
    : const AuthException(AuthErrorCode.unknown).message;
