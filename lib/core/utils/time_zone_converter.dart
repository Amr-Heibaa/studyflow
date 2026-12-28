import 'package:timezone/data/latest.dart' as time_zone_data;
import 'package:timezone/timezone.dart' as tz;

/// Loads the bundled IANA database once before any profile-zone conversion.
abstract final class TimeZoneBootstrap {
  static bool _initialized = false;

  static bool get isInitialized => _initialized;

  static void initialize() {
    if (_initialized) return;
    time_zone_data.initializeTimeZones();
    _initialized = true;
  }
}

/// Converts UTC instants and wall-clock fields using an authoritative IANA ID.
///
/// This utility never reads or falls back to the device's local time zone.
abstract final class TimeZoneConverter {
  /// Whether dates can be converted in [timeZoneId]: it is `UTC` or in the
  /// bundled database, which has no outdated names such as `Asia/Calcutta`.
  static bool isKnown(String timeZoneId) {
    try {
      locationOf(timeZoneId);
      return true;
    } on InvalidTimeZoneException {
      return false;
    }
  }

  /// Converts an instant to the student's configured wall-clock date and time.
  static DateTime utcToLocal(DateTime instant, String timeZoneId) {
    final location = locationOf(timeZoneId);
    return tz.TZDateTime.from(instant.toUtc(), location);
  }

  /// Converts wall-clock fields in [timeZoneId] to one unambiguous UTC instant.
  ///
  /// A daylight-saving gap has no matching instant and a repeated local time
  /// has two. Both cases are rejected explicitly so a caller can ask the
  /// student for another time instead of silently changing their deadline.
  static DateTime localToUtc({
    required String timeZoneId,
    required int year,
    required int month,
    required int day,
    required int hour,
    required int minute,
    int second = 0,
    int millisecond = 0,
    int microsecond = 0,
  }) {
    _validateFields(
      year: year,
      month: month,
      day: day,
      hour: hour,
      minute: minute,
      second: second,
      millisecond: millisecond,
      microsecond: microsecond,
    );
    final location = locationOf(timeZoneId);
    final wallClockAsUtc = DateTime.utc(
      year,
      month,
      day,
      hour,
      minute,
      second,
      millisecond,
      microsecond,
    );

    // Collect every offset in the transition window, then retain only UTC
    // candidates that round-trip to the requested wall-clock fields. This
    // detects zones with non-hour changes as well as ordinary DST changes.
    final offsets = <Duration>{};
    for (var hourDelta = -48; hourDelta <= 48; hourDelta++) {
      final sample = wallClockAsUtc.add(Duration(hours: hourDelta));
      offsets.add(tz.TZDateTime.from(sample, location).timeZoneOffset);
    }

    final candidates = <DateTime>[];
    for (final offset in offsets) {
      final candidate = wallClockAsUtc.subtract(offset);
      final local = tz.TZDateTime.from(candidate, location);
      if (_hasFields(
        local,
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
        second: second,
        millisecond: millisecond,
        microsecond: microsecond,
      )) {
        candidates.add(candidate.toUtc());
      }
    }
    candidates.sort();

    if (candidates.isEmpty) {
      throw NonexistentLocalTimeException(timeZoneId, wallClockAsUtc);
    }
    if (candidates.length > 1) {
      throw AmbiguousLocalTimeException(
        timeZoneId,
        wallClockAsUtc,
        List.unmodifiable(candidates),
      );
    }
    return candidates.single;
  }

  /// The zone data of [timeZoneId]; throws [InvalidTimeZoneException] for a
  /// zone that is not known.
  static tz.Location locationOf(String timeZoneId) {
    if (!TimeZoneBootstrap.isInitialized) {
      throw const TimeZoneDatabaseNotInitializedException();
    }
    final normalized = timeZoneId.trim();
    if (normalized.isEmpty) throw InvalidTimeZoneException(timeZoneId);
    // The bundled database has no entry of this name.
    if (normalized == 'UTC') return tz.UTC;
    try {
      return tz.getLocation(normalized);
    } on tz.LocationNotFoundException {
      throw InvalidTimeZoneException(timeZoneId);
    }
  }

  static void _validateFields({
    required int year,
    required int month,
    required int day,
    required int hour,
    required int minute,
    required int second,
    required int millisecond,
    required int microsecond,
  }) {
    final normalized = DateTime.utc(
      year,
      month,
      day,
      hour,
      minute,
      second,
      millisecond,
      microsecond,
    );
    if (!_hasFields(
      normalized,
      year: year,
      month: month,
      day: day,
      hour: hour,
      minute: minute,
      second: second,
      millisecond: millisecond,
      microsecond: microsecond,
    )) {
      throw ArgumentError('Invalid wall-clock date or time.');
    }
  }

  static bool _hasFields(
    DateTime value, {
    required int year,
    required int month,
    required int day,
    required int hour,
    required int minute,
    required int second,
    required int millisecond,
    required int microsecond,
  }) =>
      value.year == year &&
      value.month == month &&
      value.day == day &&
      value.hour == hour &&
      value.minute == minute &&
      value.second == second &&
      value.millisecond == millisecond &&
      value.microsecond == microsecond;
}

sealed class TimeZoneConversionException implements Exception {
  const TimeZoneConversionException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

final class TimeZoneDatabaseNotInitializedException
    extends TimeZoneConversionException {
  const TimeZoneDatabaseNotInitializedException()
    : super('The IANA time zone database has not been initialized.');
}

final class InvalidTimeZoneException extends TimeZoneConversionException {
  InvalidTimeZoneException(this.timeZoneId)
    : super('Unknown IANA time zone: $timeZoneId');

  final String timeZoneId;
}

final class NonexistentLocalTimeException extends TimeZoneConversionException {
  NonexistentLocalTimeException(this.timeZoneId, this.wallClock)
    : super(
        'This local time does not exist in $timeZoneId because of a clock change.',
      );

  final String timeZoneId;
  final DateTime wallClock;
}

final class AmbiguousLocalTimeException extends TimeZoneConversionException {
  AmbiguousLocalTimeException(
    this.timeZoneId,
    this.wallClock,
    this.candidateInstants,
  ) : super(
        'This local time occurs more than once in $timeZoneId because of a clock change.',
      );

  final String timeZoneId;
  final DateTime wallClock;
  final List<DateTime> candidateInstants;
}
