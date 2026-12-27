/// The signed-in Firebase account as the app sees it (SF-009).
///
/// Pure Dart. Only the UID and email are exposed: everything else about the
/// student lives in the `users/{uid}` profile document.
final class AuthUser {
  const AuthUser({required this.uid, required this.email, this.displayName});

  final String uid;
  final String email;

  /// Name stored on the Firebase account at registration; used only to repair
  /// a profile document that was never written.
  final String? displayName;

  @override
  bool operator ==(Object other) =>
      other is AuthUser &&
      uid == other.uid &&
      email == other.email &&
      displayName == other.displayName;

  @override
  int get hashCode => Object.hash(uid, email, displayName);

  @override
  String toString() => 'AuthUser($uid)';
}

const _ifItKeepsHappening =
    'If this keeps happening, restart your phone. As a last step, clear the '
    'storage of StudyFlow in the app settings of your phone: this removes the '
    'login and the reminders, and changes that are not synced yet are lost.';

/// Why an authentication action failed. Each code maps to one safe,
/// student-facing message; raw provider errors are never shown.
enum AuthErrorCode {
  /// Wrong email or password. Deliberately does not say which one, so the
  /// app never reveals whether an email is registered.
  invalidCredentials('Incorrect email or password.'),
  emailAlreadyInUse(
    'An account with this email already exists. Log in instead.',
  ),
  invalidEmail('Enter a valid email address.'),
  weakPassword('Choose a stronger password.'),
  tooManyRequests('Too many attempts. Wait a moment and try again.'),
  network('No connection. Check your internet and try again.'),
  accountUnavailable('This account cannot sign in right now.'),

  /// The account exists but its profile/settings could not be created.
  accountSetupFailed(
    'We could not finish setting up your account. Check your connection '
    'and try again.',
  ),

  /// An `AccountGuard` failed or did not answer, so nobody was signed in or
  /// out. Clearing the storage always works: Android then removes the login,
  /// the reminders and their channels itself.
  accountNotProtected(
    'Your phone did not confirm that reminders are off, so we stopped to keep '
    'them private. Try again. $_ifItKeepsHappening',
  ),

  /// The logout failed, and an `AccountGuard` could not undo its work.
  remindersNotRestored(
    'Logging out did not work, and some of your reminders may be missing. Try '
    'again, or stay logged in: StudyFlow tries to set them again when you '
    'leave or reopen the app. $_ifItKeepsHappening',
  ),
  unknown('Something went wrong. Please try again.');

  const AuthErrorCode(this.message);

  final String message;
}

/// Failure thrown by `AuthRepository`. [message] is always safe to display.
final class AuthException implements Exception {
  const AuthException(this.code);

  final AuthErrorCode code;

  String get message => code.message;

  @override
  String toString() => 'AuthException(${code.name})';
}
