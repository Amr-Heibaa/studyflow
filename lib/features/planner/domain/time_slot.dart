/// Time building blocks used by the planner engine (SF-005).
///
/// `LocalDate` and `MinuteRange` are the shared models from `lib/models`
/// (D-029); they are re-exported here so planner code needs one import.
/// This file only adds the planner's real-time interval and two helpers.
///
/// Pure Dart: no Flutter, Firebase or I/O.
library;

import '../../../models/local_date.dart';
import '../../../models/minute_range.dart';

export '../../../models/local_date.dart' show LocalDate;
export '../../../models/minute_range.dart' show MinuteRange;

/// Planner helper on the shared [LocalDate].
extension PlannerLocalDate on LocalDate {
  /// Midnight at the start of this date, as a wall-clock `DateTime` in the
  /// planner's local time (see `PlanInput.now`).
  DateTime get startOfDay => DateTime(year, month, day);

  /// Preserve the caller's wall-clock representation. Repositories encode
  /// profile-zone calendar fields in UTC-shaped values (not UTC instants),
  /// avoiding the device zone and its DST rules in the pure engine.
  DateTime midnightLike(DateTime reference) =>
      reference.isUtc ? DateTime.utc(year, month, day) : startOfDay;
}

/// Planner helper on the shared [MinuteRange].
extension PlannerMinuteRange on MinuteRange {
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
