import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/services/firestore_date_codec.dart';
import '../../../core/utils/clock.dart';
import '../domain/auth_user.dart';
import 'auth_repository.dart';
import 'initial_account_documents.dart';

/// [AuthRepository] backed by Firebase Auth (email/password) and Firestore.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    required this._auth,
    required this._firestore,
    this._clock = const SystemClock(),
  });

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final Clock _clock;

  /// Names typed at registration, by lower-cased email, until the profile is
  /// written. Lets a concurrent [ensureAccountInitialized] (from the auth
  /// gate) use the real name instead of a fallback.
  final _registeredNames = <String, String>{};

  /// One initialisation per UID at a time; concurrent callers share it.
  final _inFlight = <String, Future<void>>{};

  @override
  Stream<AuthUser?> watchAuthState() => _auth.authStateChanges().map(_toUser);

  @override
  Future<AuthUser> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final key = email.trim().toLowerCase();
    _registeredNames[key] = fullName.trim();
    final UserCredential credential;
    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      _registeredNames.remove(key);
      throw AuthException(mapFirebaseAuthCode(e.code));
    }
    final firebaseUser = credential.user!;
    try {
      // Best effort: lets another device repair the profile with this name.
      await firebaseUser.updateDisplayName(fullName.trim());
    } on FirebaseAuthException {
      // The profile document is the source of truth for the name.
    }
    final user = _toUser(firebaseUser)!;
    await ensureAccountInitialized(user);
    return user;
  }

  @override
  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return _toUser(credential.user)!;
    } on FirebaseAuthException catch (e) {
      throw AuthException(mapFirebaseAuthCode(e.code));
    }
  }

  @override
  Future<void> logout() => _auth.signOut();

  @override
  Future<void> ensureAccountInitialized(AuthUser user) {
    // Block body on purpose: `Map.remove` returns this same future, and
    // `whenComplete` waits for a returned future, so an arrow body would make
    // the future wait on itself forever.
    return _inFlight[user.uid] ??= _initialize(user).whenComplete(() {
      _inFlight.remove(user.uid);
    });
  }

  Future<void> _initialize(AuthUser user) async {
    final key = user.email.toLowerCase();
    final userRef = _firestore.collection('users').doc(user.uid);
    final profileRef = userRef;
    final settingsRef = userRef.collection('settings').doc('main');
    final plannerRef = userRef.collection('plannerState').doc('current');
    try {
      await _firestore.runTransaction((tx) async {
        // All reads before any write (Firestore transaction rule). A
        // document that already exists is never overwritten.
        final profile = await tx.get(profileRef);
        final settings = await tx.get(settingsRef);
        final planner = await tx.get(plannerRef);
        if (profile.exists && settings.exists && planner.exists) return;

        final docs = InitialAccountDocuments(
          user: user,
          fullName: InitialAccountDocuments.resolveFullName(
            user,
            registeredName: _registeredNames[key],
          ),
          now: _clock.now().toUtc(),
          dateCodec: firestoreDateCodec,
        );
        if (!profile.exists) tx.set(profileRef, docs.profile);
        if (!settings.exists) tx.set(settingsRef, docs.settings);
        if (!planner.exists) tx.set(plannerRef, docs.plannerState);
      });
      _registeredNames.remove(key);
    } on Exception {
      throw const AuthException(AuthErrorCode.accountSetupFailed);
    }
  }

  static AuthUser? _toUser(User? user) => user == null
      ? null
      : AuthUser(
          uid: user.uid,
          email: user.email ?? '',
          displayName: user.displayName,
        );
}

/// Maps Firebase Auth error codes to safe messages. Unknown codes fall back
/// to a generic message; the raw code/message is never shown.
AuthErrorCode mapFirebaseAuthCode(String code) => switch (code) {
  'invalid-credential' ||
  'wrong-password' ||
  'user-not-found' ||
  'INVALID_LOGIN_CREDENTIALS' => AuthErrorCode.invalidCredentials,
  'email-already-in-use' => AuthErrorCode.emailAlreadyInUse,
  'invalid-email' => AuthErrorCode.invalidEmail,
  'weak-password' => AuthErrorCode.weakPassword,
  'too-many-requests' => AuthErrorCode.tooManyRequests,
  'network-request-failed' => AuthErrorCode.network,
  'user-disabled' ||
  'operation-not-allowed' => AuthErrorCode.accountUnavailable,
  _ => AuthErrorCode.unknown,
};
