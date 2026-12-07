import 'model_validation_exception.dart';

final _isoDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// A calendar date in the student's IANA time zone, without a time or zone
/// (D-024, D-P08). Used for availability overrides (`YYYY-MM-DD` document IDs)
/// and the planner's day keys.
///
/// Arithmetic uses the proleptic Gregorian calendar in UTC internally, so
/// daylight-saving changes never skip or repeat a date. Converting an instant
/// to a [LocalDate] is the caller's job: convert to the student's zone first,
/// then use [LocalDate.fromDateTime].
final class LocalDate implements Comparable<LocalDate> {
  factory LocalDate(int year, int month, int day) {
    final errors = validateFields(year, month, day);
    if (errors.isNotEmpty) {
      throw ModelValidationException('LocalDate', List.unmodifiable(errors));
    }
    return LocalDate._(year, month, day);
  }

  const LocalDate._(this.year, this.month, this.day);

  /// The wall-clock date of [dateTime]; its time and zone are ignored.
  factory LocalDate.fromDateTime(DateTime dateTime) =>
      LocalDate._(dateTime.year, dateTime.month, dateTime.day);

  /// Parses a strict `YYYY-MM-DD` string. Throws [FormatException] for a
  /// malformed string and [ModelValidationException] for an impossible date
  /// such as `2026-02-30`.
  factory LocalDate.parse(String value) {
    final match = _isoDatePattern.firstMatch(value);
    if (match == null) {
      throw FormatException('Expected a YYYY-MM-DD date, got "$value".');
    }
    return LocalDate(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    );
  }

  final int year;
  final int month;
  final int day;

  static List<String> validateFields(int year, int month, int day) {
    final errors = <String>[];
    if (year < 1 || year > 9999) errors.add('year must be from 1 to 9999');
    if (month < 1 || month > 12) {
      errors.add('month must be from 1 to 12');
    } else {
      final probe = DateTime.utc(year, month, day);
      if (day < 1 || probe.month != month || probe.day != day) {
        errors.add('day $day does not exist in $year-$month');
      }
    }
    return errors;
  }

  DateTime get _utcMidnight => DateTime.utc(year, month, day);

  /// ISO weekday: 1 = Monday … 7 = Sunday.
  int get isoWeekday => _utcMidnight.weekday;

  /// The date [days] calendar days later (negative goes back).
  LocalDate addDays(int days) =>
      LocalDate.fromDateTime(DateTime.utc(year, month, day + days));

  /// Whole calendar days from this date to [other].
  int daysUntil(LocalDate other) =>
      other._utcMidnight.difference(_utcMidnight).inDays;

  /// `YYYY-MM-DD`, the stored form and override document ID.
  String toIsoString() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  bool isBefore(LocalDate other) => compareTo(other) < 0;

  bool isAfter(LocalDate other) => compareTo(other) > 0;

  @override
  int compareTo(LocalDate other) => year != other.year
      ? year.compareTo(other.year)
      : month != other.month
      ? month.compareTo(other.month)
      : day.compareTo(other.day);

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toIsoString();
}
