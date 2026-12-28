/// Validation shared by the SF-004 calendar, availability and settings models.
///
/// Recurring schedules use local wall-clock semantics (D-024): an ISO weekday
/// plus minutes from local midnight in the student's IANA time zone. They are
/// not instants and are never converted to UTC.
library;

/// Minutes in one local calendar day. `endMinute` may equal this value
/// (end of day); a range never crosses midnight.
const minutesPerDay = 24 * 60;

/// ISO 8601 weekday numbers, matching `DateTime.weekday`.
const isoMonday = DateTime.monday;
const isoSunday = DateTime.sunday;

/// ISO weekdays in the order the app shows them: the week starts on Saturday.
const weekDays = [6, 7, 1, 2, 3, 4, 5];

/// Returns an error when [dayOfWeek] is not an ISO weekday (1 = Monday …
/// 7 = Sunday).
List<String> validateIsoWeekday(int dayOfWeek, {String field = 'dayOfWeek'}) {
  if (dayOfWeek < isoMonday || dayOfWeek > isoSunday) {
    return ['$field must be an ISO weekday from 1 (Monday) to 7 (Sunday)'];
  }
  return const [];
}

/// Returns errors when `[startMinute, endMinute)` is not a non-empty range
/// inside one local day (0 ≤ start < end ≤ 1440).
List<String> validateMinuteInterval(
  int startMinute,
  int endMinute, {
  String field = 'time range',
}) {
  final errors = <String>[];
  if (startMinute < 0 || startMinute >= minutesPerDay) {
    errors.add('$field startMinute must be from 0 to ${minutesPerDay - 1}');
  }
  if (endMinute <= 0 || endMinute > minutesPerDay) {
    errors.add('$field endMinute must be from 1 to $minutesPerDay');
  }
  if (endMinute <= startMinute) {
    errors.add('$field endMinute must be after startMinute');
  }
  return errors;
}
