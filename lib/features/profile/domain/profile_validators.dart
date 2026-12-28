import '../../../core/utils/time_zone_converter.dart';
import '../../auth/domain/auth_validators.dart';

/// Form validation for the profile and first-time setup (SF-010). Pure Dart.
///
/// Each function returns null when the value is valid, otherwise a short
/// student-facing message (the `FormField.validator` convention).
abstract final class ProfileValidators {
  static const maxUniversityLength = 120;

  /// IANA zone such as `Africa/Cairo`, `America/Argentina/Buenos_Aires` or
  /// `UTC`. [timeZone] also checks that the app can convert dates in it
  /// (D-057), so the zone data must be loaded, as `main()` does.
  static final _ianaZone = RegExp(r'^(UTC|[A-Za-z]+(?:/[A-Za-z0-9_+\-]+)+)$');

  /// Same rule as registration (SF-009).
  static String? fullName(String? value) => AuthValidators.fullName(value);

  static String? university(String? value) {
    final university = value?.trim() ?? '';
    if (university.length > maxUniversityLength) {
      return 'Use at most $maxUniversityLength characters.';
    }
    return null;
  }

  static String? timeZone(String? value) {
    final zone = value?.trim() ?? '';
    if (zone.isEmpty) return 'Enter your time zone.';
    if (!_ianaZone.hasMatch(zone)) {
      return 'Use a time zone like Africa/Cairo.';
    }
    if (!TimeZoneConverter.isKnown(zone)) {
      return 'Unknown time zone. Use one like Africa/Cairo.';
    }
    return null;
  }

  /// Up to two initials for the avatar, e.g. "Mona Adel" → "MA".
  static String initials(String fullName) {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    String firstOf(String word) => String.fromCharCode(word.runes.first);
    final last = parts.length > 1 ? firstOf(parts.last) : '';
    return (firstOf(parts.first) + last).toUpperCase();
  }
}
