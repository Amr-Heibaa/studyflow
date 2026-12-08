/// Form validation for the auth screens (SF-009). Pure Dart.
///
/// Each function returns null when the value is valid, otherwise a short
/// student-facing message (the `FormField.validator` convention).
abstract final class AuthValidators {
  static const minPasswordLength = 8;
  static const maxNameLength = 100;

  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  static String? fullName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Enter your full name.';
    if (name.length > maxNameLength) {
      return 'Use at most $maxNameLength characters.';
    }
    return null;
  }

  static String? email(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email.';
    if (!_email.hasMatch(email)) return 'Enter a valid email address.';
    return null;
  }

  /// Login only checks presence: the password policy is never revealed on
  /// the login screen, and older accounts are not locked out by it.
  static String? loginPassword(String? value) =>
      (value == null || value.isEmpty) ? 'Enter your password.' : null;

  /// Registration policy from the approved design: 8+ characters with a
  /// number and a capital letter.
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

  static String? confirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) return 'Re-enter your password.';
    if (value != password) return 'Passwords do not match.';
    return null;
  }

  /// 0–4 for the strength meter: length ≥ 8, a number, a capital letter,
  /// and length ≥ 12 or a symbol.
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
