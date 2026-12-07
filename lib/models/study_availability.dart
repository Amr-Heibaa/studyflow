import 'calendar_validation.dart';
import 'local_date.dart';
import 'minute_range.dart';
import 'model_date_codec.dart';
import 'model_parsing.dart';
import 'model_validation_exception.dart';

/// The student's usual free time per ISO weekday
/// (`users/{uid}/availability/weekly`).
///
/// Intervals are local wall-clock minutes (D-024) and are normalized on
/// construction (sorted, overlapping/touching ranges merged). A weekday with no
/// ranges means "not available"; recurring unavailability is the gaps.
final class StudyAvailability {
  factory StudyAvailability({
    required Map<int, List<MinuteRange>> days,
    required DateTime updatedAt,
  }) {
    final errors = <String>[
      for (final day in days.keys)
        ...validateIsoWeekday(day, field: 'days key $day'),
    ];
    if (errors.isNotEmpty) {
      throw ModelValidationException(
        'StudyAvailability',
        List.unmodifiable(errors),
      );
    }
    return StudyAvailability._(
      days: Map.unmodifiable({
        for (var day = isoMonday; day <= isoSunday; day++)
          day: MinuteRange.normalize(days[day] ?? const []),
      }),
      updatedAt: updatedAt.toUtc(),
    );
  }

  /// No free time on any day (new accounts start empty).
  factory StudyAvailability.empty({required DateTime updatedAt}) =>
      StudyAvailability(days: const {}, updatedAt: updatedAt);

  const StudyAvailability._({required this.days, required this.updatedAt});

  /// Reads `{days: {"1": [{startMinute, endMinute}], …}, updatedAt}`.
  /// A missing weekday key reads as "not available".
  factory StudyAvailability.fromMap({
    required Map<String, Object?> map,
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) {
    final rawDays = map['days'];
    if (rawDays is! Map) {
      throw const FormatException('Expected "days" to be a map.');
    }
    final days = <int, List<MinuteRange>>{};
    for (final MapEntry(:key, :value) in rawDays.entries) {
      final day = key is String ? int.tryParse(key) : null;
      if (day == null || '$day' != key) {
        throw FormatException('Expected "days" keys "1".."7", got "$key".');
      }
      days[day] = readMinuteRanges(value, 'days.$key');
    }
    return StudyAvailability(
      days: days,
      updatedAt: readDateTime(map, 'updatedAt', dateCodec),
    );
  }

  /// All seven ISO weekdays, each with normalized ranges (possibly empty).
  final Map<int, List<MinuteRange>> days;
  final DateTime updatedAt;

  /// Free ranges on ISO weekday [dayOfWeek].
  List<MinuteRange> slotsFor(int dayOfWeek) => days[dayOfWeek] ?? const [];

  /// Free ranges on [date], before any override is applied.
  List<MinuteRange> slotsOn(LocalDate date) => slotsFor(date.isoWeekday);

  /// Writes all seven weekdays so a merging write never keeps stale days.
  Map<String, Object?> toMap({
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) => <String, Object?>{
    'days': <String, Object?>{
      for (var day = isoMonday; day <= isoSunday; day++)
        '$day': [for (final range in slotsFor(day)) range.toMap()],
    },
    'updatedAt': dateCodec.encode(updatedAt),
  };

  StudyAvailability copyWith({
    Map<int, List<MinuteRange>>? days,
    DateTime? updatedAt,
  }) => StudyAvailability(
    days: days ?? this.days,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StudyAvailability &&
          updatedAt == other.updatedAt &&
          [for (var day = isoMonday; day <= isoSunday; day++) day]
              .every((day) => _sameRanges(slotsFor(day), other.slotsFor(day)));

  @override
  int get hashCode => Object.hash(updatedAt, Object.hashAll(_flatRanges()));

  Iterable<Object> _flatRanges() sync* {
    for (var day = isoMonday; day <= isoSunday; day++) {
      yield day;
      yield* slotsFor(day);
    }
  }
}

bool _sameRanges(List<MinuteRange> left, List<MinuteRange> right) {
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return false;
  }
  return true;
}
