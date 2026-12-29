/// The signed-in student.
final class AuthUser {
  const AuthUser({required this.uid, required this.email, this.displayName});

  final String uid;
  final String email;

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

/// The sign-in errors and their messages.
enum AuthErrorCode {
  invalidCredentials('Incorrect email or password.'),
  emailAlreadyInUse(
    'An account with this email already exists. Log in instead.',
  ),
  invalidEmail('Enter a valid email address.'),
  weakPassword('Choose a stronger password.'),
  tooManyRequests('Too many attempts. Wait a moment and try again.'),
  network('No connection. Check your internet and try again.'),
  accountUnavailable('This account cannot sign in right now.'),

  accountSetupFailed(
    'We could not finish setting up your account. Check your connection '
    'and try again.',
  ),

  accountNotProtected(
    'Your phone did not confirm that reminders are off, so we stopped to keep '
    'them private. Try again. $_ifItKeepsHappening',
  ),

  remindersNotRestored(
    'Logging out did not work, and some of your reminders may be missing. Try '
    'again, or stay logged in: StudyFlow tries to set them again when you '
    'leave or reopen the app. $_ifItKeepsHappening',
  ),
  unknown('Something went wrong. Please try again.');

  const AuthErrorCode(this.message);

  final String message;
}

/// The error thrown when a sign-in action fails.
final class AuthException implements Exception {
  const AuthException(this.code);

  final AuthErrorCode code;

  String get message => code.message;

  @override
  String toString() => 'AuthException(${code.name})';
}
