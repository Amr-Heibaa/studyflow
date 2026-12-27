import 'dart:async';

import 'package:studyflow/features/auth/data/auth_repository.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';

/// In-memory [AuthRepository] for provider and widget tests. Synthetic
/// accounts only; never use it as demo data.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AuthUser? signedIn}) : _current = signedIn {
    if (signedIn != null) {
      _accounts[signedIn.email] = (uid: signedIn.uid, password: 'Password1');
    }
  }

  final _accounts = <String, ({String uid, String password})>{};
  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _current;
  var _nextUid = 1;

  /// UIDs whose account documents exist, with how many times each was
  /// actually created (must stay at 1).
  final initialized = <String, int>{};

  /// Number of upcoming [ensureAccountInitialized] calls that fail.
  int failSetupTimes = 0;

  /// Makes [logout] fail.
  Object? logoutError;
  int logoutCalls = 0;

  /// Holds [ensureAccountInitialized], as while the documents are created.
  Completer<void>? setupGate;

  /// Completes login/register; tests can hold it to observe loading.
  Completer<void>? gate;

  AuthUser? get current => _current;

  void _emit(AuthUser? user) {
    _current = user;
    _controller.add(user);
  }

  @override
  Stream<AuthUser?> watchAuthState() async* {
    yield _current;
    yield* _controller.stream;
  }

  @override
  Future<AuthUser> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    await gate?.future;
    final key = email.trim().toLowerCase();
    if (_accounts.containsKey(key)) {
      throw const AuthException(AuthErrorCode.emailAlreadyInUse);
    }
    final uid = 'uid-${_nextUid++}';
    _accounts[key] = (uid: uid, password: password);
    final user = AuthUser(uid: uid, email: key, displayName: fullName);
    _emit(user);
    await ensureAccountInitialized(user);
    return user;
  }

  @override
  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    await gate?.future;
    final key = email.trim().toLowerCase();
    final account = _accounts[key];
    if (account == null || account.password != password) {
      throw const AuthException(AuthErrorCode.invalidCredentials);
    }
    final user = AuthUser(uid: account.uid, email: key);
    _emit(user);
    return user;
  }

  @override
  Future<void> logout() async {
    logoutCalls++;
    if (logoutError case final error?) throw error;
    _emit(null);
  }

  @override
  Future<void> ensureAccountInitialized(AuthUser user) async {
    await setupGate?.future;
    if (failSetupTimes > 0) {
      failSetupTimes--;
      throw const AuthException(AuthErrorCode.accountSetupFailed);
    }
    initialized.putIfAbsent(user.uid, () => 1);
  }

  void addAccount(String email, String password, {required String uid}) =>
      _accounts[email] = (uid: uid, password: password);
}
