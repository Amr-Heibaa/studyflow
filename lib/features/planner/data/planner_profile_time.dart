import '../../../core/utils/time_zone_converter.dart';
import '../domain/time_slot.dart';

/// A UTC-shaped DateTime carrying wall-clock fields, NOT a UTC instant.
/// Keeping all engine arithmetic on this representation avoids depending on
/// the device's selected zone (including its DST transitions).
DateTime wallFields(DateTime value) => DateTime.utc(
  value.year,
  value.month,
  value.day,
  value.hour,
  value.minute,
  value.second,
  value.millisecond,
  value.microsecond,
);

DateTime profileWallTime(DateTime instant, String zone) =>
    wallFields(TimeZoneConverter.utcToLocal(instant, zone));

DateTime profileInstant(DateTime wall, String zone) =>
    TimeZoneConverter.localToUtc(
      timeZoneId: zone,
      year: wall.year,
      month: wall.month,
      day: wall.day,
      hour: wall.hour,
      minute: wall.minute,
      second: wall.second,
      millisecond: wall.millisecond,
      microsecond: wall.microsecond,
    );

/// Start of the local calendar day, even if midnight falls in a DST gap.
/// A repeated midnight uses the first instant. This is a calendar boundary,
/// not a student-entered/session time (which is always strict).
DateTime profileDayBoundary(LocalDate date, String zone) {
  final midnight = DateTime.utc(date.year, date.month, date.day);
  for (var minute = 0; minute <= 1440; minute++) {
    try {
      return profileInstant(midnight.add(Duration(minutes: minute)), zone);
    } on NonexistentLocalTimeException {
      continue;
    } on AmbiguousLocalTimeException catch (error) {
      return error.candidateInstants.first;
    }
  }
  throw StateError('Unable to resolve calendar day boundary.');
}

/// Wall-clock time from [from] for [days] days in which no session can be
/// placed: the hour a clock change skips or repeats, and the minute before
/// it, because a session may not end on that boundary either
/// ([resolveProfileSlot]).
List<TimeSlot> clockChangeSlots(LocalDate from, int days, String zone) {
  // Zones change on a quarter hour. One day of margin covers any UTC offset.
  final first = DateTime.utc(from.year, from.month, from.day - 1);
  final last = first.add(Duration(days: days + 2));
  const step = Duration(minutes: 15);
  final result = <TimeSlot>[];
  var offset = profileWallTime(first, zone).difference(first);
  for (var at = first.add(step); !at.isAfter(last); at = at.add(step)) {
    final next = profileWallTime(at, zone).difference(at);
    if (next == offset) continue;
    final forward = next > offset;
    result.add(
      TimeSlot(
        at.add(forward ? offset : next).subtract(const Duration(minutes: 1)),
        at.add(forward ? next : offset),
      ),
    );
    offset = next;
  }
  return result;
}

/// A session's wall-clock interval must map to unambiguous actual instants
/// with the SAME elapsed minutes. Do not silently move it over a DST jump.
TimeSlot resolveProfileSlot(TimeSlot slot, String zone) {
  final startWall = wallFields(slot.start);
  final endWall = wallFields(slot.end);
  if (startWall.second != 0 ||
      startWall.millisecond != 0 ||
      startWall.microsecond != 0 ||
      endWall.second != 0 ||
      endWall.millisecond != 0 ||
      endWall.microsecond != 0 ||
      !endWall.isAfter(startWall)) {
    throw const FormatException(
      'Session times must be positive whole minutes.',
    );
  }
  final start = profileInstant(startWall, zone);
  final end = profileInstant(endWall, zone);
  if (!end.isAfter(start) ||
      end.difference(start) != endWall.difference(startWall)) {
    throw const FormatException('Session crosses a clock change.');
  }
  return TimeSlot(start, end);
}
