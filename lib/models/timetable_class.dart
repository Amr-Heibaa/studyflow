import 'calendar_enums.dart';
import 'calendar_validation.dart';
import 'minute_range.dart';
import 'model_date_codec.dart';
import 'model_parsing.dart';
import 'model_validation_exception.dart';

const _unset = Object();

/// A recurring lecture, tutorial or lab (`users/{uid}/classes/{classId}`).
///
/// [dayOfWeek] and the minute range are local wall-clock values in the
/// student's time zone (D-024), e.g. Monday 09:00–10:30 is
/// `dayOfWeek: 1, startMinute: 540, endMinute: 630`. A class never crosses
/// midnight. [createdAt] and [updatedAt] are instants, normalized to UTC.
final class TimetableClass {
  factory TimetableClass({
    required String id,
    required String courseId,
    required TimetableClassType type,
    required int dayOfWeek,
    required int startMinute,
    required int endMinute,
    String? location,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) {
    final errors = validateFields(
      id: id,
      courseId: courseId,
      dayOfWeek: dayOfWeek,
      startMinute: startMinute,
      endMinute: endMinute,
      location: location,
      createdAt: createdAt.toUtc(),
      updatedAt: updatedAt.toUtc(),
    );
    if (errors.isNotEmpty) {
      throw ModelValidationException(
        'TimetableClass',
        List.unmodifiable(errors),
      );
    }
    return TimetableClass._(
      id: id,
      courseId: courseId,
      type: type,
      dayOfWeek: dayOfWeek,
      startMinute: startMinute,
      endMinute: endMinute,
      location: location,
      createdAt: createdAt.toUtc(),
      updatedAt: updatedAt.toUtc(),
    );
  }

  const TimetableClass._({
    required this.id,
    required this.courseId,
    required this.type,
    required this.dayOfWeek,
    required this.startMinute,
    required this.endMinute,
    required this.location,
    required this.createdAt,
    required this.updatedAt,
  });

  factory TimetableClass.fromMap({
    required String id,
    required Map<String, Object?> map,
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) => TimetableClass(
    id: id,
    courseId: readString(map, 'courseId'),
    type: readEnum(map, 'type', TimetableClassType.values),
    dayOfWeek: readInt(map, 'dayOfWeek'),
    startMinute: readInt(map, 'startMinute'),
    endMinute: readInt(map, 'endMinute'),
    location: readOptionalString(map, 'location'),
    createdAt: readDateTime(map, 'createdAt', dateCodec),
    updatedAt: readDateTime(map, 'updatedAt', dateCodec),
  );

  final String id;
  final String courseId;
  final TimetableClassType type;

  /// ISO weekday: 1 = Monday … 7 = Sunday.
  final int dayOfWeek;

  /// Minutes from local midnight, inclusive.
  final int startMinute;

  /// Minutes from local midnight, exclusive (at most 1440).
  final int endMinute;
  final String? location;
  final DateTime createdAt;
  final DateTime updatedAt;

  int get durationMinutes => endMinute - startMinute;

  /// The class time as a [MinuteRange] (already validated).
  MinuteRange get timeRange => MinuteRange(startMinute, endMinute);

  static List<String> validateFields({
    required String id,
    required String courseId,
    required int dayOfWeek,
    required int startMinute,
    required int endMinute,
    String? location,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) {
    final errors = <String>[];
    if (id.trim().isEmpty) errors.add('id is required');
    if (courseId.trim().isEmpty) errors.add('courseId is required');
    errors
      ..addAll(validateIsoWeekday(dayOfWeek))
      ..addAll(validateMinuteInterval(startMinute, endMinute, field: 'class'));
    if (location != null && location.trim().isEmpty) {
      errors.add('location must be null or non-empty');
    }
    if (updatedAt.isBefore(createdAt)) {
      errors.add('updatedAt cannot be before createdAt');
    }
    return errors;
  }

  Map<String, Object?> toMap({
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) => <String, Object?>{
    'courseId': courseId,
    'type': type.name,
    'dayOfWeek': dayOfWeek,
    'startMinute': startMinute,
    'endMinute': endMinute,
    'location': location,
    'createdAt': dateCodec.encode(createdAt),
    'updatedAt': dateCodec.encode(updatedAt),
  };

  TimetableClass copyWith({
    String? id,
    String? courseId,
    TimetableClassType? type,
    int? dayOfWeek,
    int? startMinute,
    int? endMinute,
    Object? location = _unset,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => TimetableClass(
    id: id ?? this.id,
    courseId: courseId ?? this.courseId,
    type: type ?? this.type,
    dayOfWeek: dayOfWeek ?? this.dayOfWeek,
    startMinute: startMinute ?? this.startMinute,
    endMinute: endMinute ?? this.endMinute,
    location: identical(location, _unset) ? this.location : location as String?,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimetableClass &&
          id == other.id &&
          courseId == other.courseId &&
          type == other.type &&
          dayOfWeek == other.dayOfWeek &&
          startMinute == other.startMinute &&
          endMinute == other.endMinute &&
          location == other.location &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    courseId,
    type,
    dayOfWeek,
    startMinute,
    endMinute,
    location,
    createdAt,
    updatedAt,
  );
}
