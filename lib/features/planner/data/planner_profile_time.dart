import '../../../core/utils/time_zone_converter.dart';
import '../domain/time_slot.dart';

/// Uses UTC-shaped wall-clock fields, not actual UTC instants.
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

// Converts an instant to profile-local wall time.
DateTime profileWallTime(DateTime instant, String zone) =>
    wallFields(TimeZoneConverter.utcToLocal(instant, zone));

// Converts profile-local wall time to an actual instant.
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

/// Finds the local day boundary even when midnight is skipped or repeated.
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

/// The hours affected by a clock change, so no session is placed there.
List<TimeSlot> clockChangeSlots(LocalDate from, int days, String zone) {
  // One extra day covers any time zone.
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

/// Rejects ambiguous times or DST changes that alter session duration.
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
