/// Checks the login and register fields.
abstract final class AuthValidators {
  static const minPasswordLength = 8;
  static const maxNameLength = 100;

  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  /// Checks the name.
  static String? fullName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Enter your full name.';
    if (name.length > maxNameLength) {
      return 'Use at most $maxNameLength characters.';
    }
    return null;
  }

  /// Checks the email.
  static String? email(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email.';
    if (!_email.hasMatch(email)) return 'Enter a valid email address.';
    return null;
  }

  /// Checks that a password was typed.
  static String? loginPassword(String? value) =>
      (value == null || value.isEmpty) ? 'Enter your password.' : null;

  /// Checks the rules for a new password.
  static String? newPassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) return 'Enter a password.';
    if (password.length < minPasswordLength) {
      return 'Use at least $minPasswordLength characters.';
    }
    if (!password.contains(RegExp('[0-9]'))) return 'Add at least one number.';
    if (!password.contains(RegExp('[A-Z]'))) {
      return 'Add at least one capital letter.';
    }
    return null;
  }

  /// Checks that both passwords match.
  static String? confirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) return 'Re-enter your password.';
    if (value != password) return 'Passwords do not match.';
    return null;
  }

  /// Scores the password from 0 to 4.
  static int passwordStrength(String password) {
    var score = 0;
    if (password.length >= minPasswordLength) score++;
    if (password.contains(RegExp('[0-9]'))) score++;
    if (password.contains(RegExp('[A-Z]'))) score++;
    if (password.length >= 12 || password.contains(RegExp(r'[^A-Za-z0-9]'))) {
      score++;
    }
    return score;
  }
}
