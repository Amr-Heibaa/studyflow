import 'calendar_validation.dart';
import 'model_parsing.dart';
import 'model_validation_exception.dart';

/// A local time-of-day interval `[startMinute, endMinute)` in minutes from
/// local midnight (D-024, D-P08). Stored as `{startMinute, endMinute}` in
/// availability and overrides. Example: 09:00–10:30 is `MinuteRange(540, 630)`.
///
/// A range never crosses midnight: 22:00–01:00 is two ranges on two dates.
final class MinuteRange implements Comparable<MinuteRange> {
  factory MinuteRange(int startMinute, int endMinute) {
    final errors = validateMinuteInterval(startMinute, endMinute);
    if (errors.isNotEmpty) {
      throw ModelValidationException('MinuteRange', List.unmodifiable(errors));
    }
    return MinuteRange._(startMinute, endMinute);
  }

  const MinuteRange._(this.startMinute, this.endMinute);

  factory MinuteRange.fromMap(Map<String, Object?> map) =>
      MinuteRange(readInt(map, 'startMinute'), readInt(map, 'endMinute'));

  final int startMinute;
  final int endMinute;

  int get durationMinutes => endMinute - startMinute;

  /// True if the ranges share at least one minute. Touching ranges
  /// (one ends exactly when the other starts) do not overlap.
  bool overlaps(MinuteRange other) =>
      startMinute < other.endMinute && other.startMinute < endMinute;

  Map<String, Object?> toMap() => <String, Object?>{
    'startMinute': startMinute,
    'endMinute': endMinute,
  };

  /// Sorts [ranges] and merges overlapping or touching ones, e.g.
  /// `[9:00–10:00, 9:30–11:00, 11:00–12:00]` → `[9:00–12:00]`.
  static List<MinuteRange> normalize(Iterable<MinuteRange> ranges) {
    final sorted = [...ranges]..sort();
    final merged = <MinuteRange>[];
    for (final range in sorted) {
      if (merged.isNotEmpty && range.startMinute <= merged.last.endMinute) {
        final last = merged.removeAt(merged.length - 1);
        merged.add(
          MinuteRange._(
            last.startMinute,
            range.endMinute > last.endMinute ? range.endMinute : last.endMinute,
          ),
        );
      } else {
        merged.add(range);
      }
    }
    return List.unmodifiable(merged);
  }

  @override
  int compareTo(MinuteRange other) => startMinute != other.startMinute
      ? startMinute.compareTo(other.startMinute)
      : endMinute.compareTo(other.endMinute);

  @override
  bool operator ==(Object other) =>
      other is MinuteRange &&
      other.startMinute == startMinute &&
      other.endMinute == endMinute;

  @override
  int get hashCode => Object.hash(startMinute, endMinute);

  @override
  String toString() => '${_clock(startMinute)}–${_clock(endMinute)}';

  static String _clock(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:'
      '${(minute % 60).toString().padLeft(2, '0')}';
}

/// Reads a stored list of `{startMinute, endMinute}` maps.
List<MinuteRange> readMinuteRanges(Object? value, String field) {
  if (value is! List) {
    throw FormatException('Expected "$field" to be a list of time ranges.');
  }
  return [
    for (final item in value)
      if (item is Map)
        MinuteRange.fromMap(Map<String, Object?>.from(item))
      else
        throw FormatException('Expected "$field" items to be time ranges.'),
  ];
}
