import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/services/firestore_date_codec.dart';
import '../../../core/utils/clock.dart';
import '../domain/auth_user.dart';
import 'auth_repository.dart';
import 'initial_account_documents.dart';

/// Handles accounts with Firebase Auth and Firestore.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    required this._auth,
    required this._firestore,
    this._clock = const SystemClock(),
  });

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final Clock _clock;

  final _registeredNames = <String, String>{};

  final _inFlight = <String, Future<void>>{};

  /// Watches who is signed in.
  @override
  Stream<AuthUser?> watchAuthState() => _auth.authStateChanges().map(_toUser);

  /// Creates the account and its starting data.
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
      await firebaseUser.updateDisplayName(fullName.trim());
    } on FirebaseAuthException {
      // The profile already has the name.
    }
    final user = _toUser(firebaseUser)!;
    await ensureAccountInitialized(user);
    return user;
  }

  /// Signs in with email and password.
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

  /// Signs out of Firebase.
  @override
  Future<void> logout() => _auth.signOut();

  /// Runs account setup once at a time.
  @override
  Future<void> ensureAccountInitialized(AuthUser user) {
    return _inFlight[user.uid] ??= _initialize(user).whenComplete(() {
      _inFlight.remove(user.uid);
    });
  }

  /// Saves the profile, settings and planner state if missing.
  Future<void> _initialize(AuthUser user) async {
    final key = user.email.toLowerCase();
    final userRef = _firestore.collection('users').doc(user.uid);
    final profileRef = userRef;
    final settingsRef = userRef.collection('settings').doc('main');
    final plannerRef = userRef.collection('plannerState').doc('current');
    try {
      await _firestore.runTransaction((tx) async {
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

  /// Turns a Firebase user into an app user.
  static AuthUser? _toUser(User? user) => user == null
      ? null
      : AuthUser(
          uid: user.uid,
          email: user.email ?? '',
          displayName: user.displayName,
        );
}

/// Turns a Firebase error code into an app error.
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
