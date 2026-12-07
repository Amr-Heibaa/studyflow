/// Time building blocks used by the planner engine (SF-005).
///
/// Pure Dart: no Flutter, Firebase or I/O.
library;

/// A calendar date in the student's local time zone, without a time.
/// Used as the key for dated availability overrides.
class LocalDate {
  LocalDate(this.year, this.month, this.day)
    : assert(month >= 1 && month <= 12),
      assert(day >= 1 && day <= 31);

  /// The local date of [dateTime] (its time part is dropped).
  factory LocalDate.fromDateTime(DateTime dateTime) =>
      LocalDate(dateTime.year, dateTime.month, dateTime.day);

  final int year;
  final int month;
  final int day;

  /// Local midnight at the start of this date.
  DateTime get startOfDay => DateTime(year, month, day);

  /// The date [days] calendar days later. Uses the calendar, not 24-hour
  /// steps, so daylight-saving changes never skip or repeat a date.
  LocalDate addDays(int days) =>
      LocalDate.fromDateTime(DateTime(year, month, day + days));

  // == and hashCode let LocalDate work as a Map key (see PlanInput.overrides).
  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);
}

/// A time-of-day interval in minutes from local midnight, `[start, end)`.
/// Matches the `{startMinute, endMinute}` intervals stored for classes and
/// availability. Example: 9:00–10:30 is `MinuteRange(540, 630)`.
class MinuteRange {
  const MinuteRange(this.startMinute, this.endMinute)
    : assert(startMinute >= 0),
      assert(endMinute <= 24 * 60),
      assert(endMinute > startMinute);

  final int startMinute;
  final int endMinute;

  /// The real interval this range covers on [date].
  TimeSlot on(LocalDate date) => TimeSlot(
    date.startOfDay.add(Duration(minutes: startMinute)),
    date.startOfDay.add(Duration(minutes: endMinute)),
  );
}

/// A concrete interval of real time, `[start, end)`.
class TimeSlot {
  TimeSlot(this.start, this.end) : assert(end.isAfter(start));

  final DateTime start;
  final DateTime end;

  /// True if the two intervals share at least one instant.
  /// Touching intervals (one ends exactly when the other starts) don't overlap.
  bool overlaps(TimeSlot other) =>
      start.isBefore(other.end) && other.start.isBefore(end);
}
