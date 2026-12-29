import 'academic_enums.dart';
import 'model_date_codec.dart';
import 'model_parsing.dart';
import 'model_validation_exception.dart';

const _unset = Object();
final _hexColourPattern = RegExp(r'^#[0-9A-Fa-f]{6}$');

/// A course owned by the authenticated student.
final class Course {
  // Creates a validated course.
  factory Course({
    required String id,
    required String name,
    String? code,
    String? instructor,
    int? creditHours,
    required CourseDifficulty difficulty,
    required String color,
    required bool isArchived,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? archivedAt,
  }) {
    final errors = validateFields(
      id: id,
      name: name,
      code: code,
      instructor: instructor,
      creditHours: creditHours,
      color: color,
      isArchived: isArchived,
      createdAt: createdAt.toUtc(),
      updatedAt: updatedAt.toUtc(),
      archivedAt: archivedAt?.toUtc(),
    );
    if (errors.isNotEmpty) {
      throw ModelValidationException('Course', List.unmodifiable(errors));
    }
    return Course._(
      id: id,
      name: name,
      code: code,
      instructor: instructor,
      creditHours: creditHours,
      difficulty: difficulty,
      color: color,
      isArchived: isArchived,
      createdAt: createdAt.toUtc(),
      updatedAt: updatedAt.toUtc(),
      archivedAt: archivedAt?.toUtc(),
    );
  }

  const Course._({
    required this.id,
    required this.name,
    required this.code,
    required this.instructor,
    required this.creditHours,
    required this.difficulty,
    required this.color,
    required this.isArchived,
    required this.createdAt,
    required this.updatedAt,
    required this.archivedAt,
  });

  // Reads a course from stored fields.
  factory Course.fromMap({
    required String id,
    required Map<String, Object?> map,
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) => Course(
    id: id,
    name: readString(map, 'name'),
    code: readOptionalString(map, 'code'),
    instructor: readOptionalString(map, 'instructor'),
    creditHours: readOptionalInt(map, 'creditHours'),
    difficulty: readEnum(map, 'difficulty', CourseDifficulty.values),
    color: readString(map, 'color'),
    isArchived: readBool(map, 'isArchived'),
    createdAt: readDateTime(map, 'createdAt', dateCodec),
    updatedAt: readDateTime(map, 'updatedAt', dateCodec),
    archivedAt: readOptionalDateTime(map, 'archivedAt', dateCodec),
  );

  final String id;
  final String name;
  final String? code;
  final String? instructor;
  final int? creditHours;
  final CourseDifficulty difficulty;
  final String color;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? archivedAt;

  // Checks the course fields.
  static List<String> validateFields({
    required String id,
    required String name,
    String? code,
    String? instructor,
    int? creditHours,
    required String color,
    required bool isArchived,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? archivedAt,
  }) {
    final errors = <String>[];
    if (id.trim().isEmpty) errors.add('id is required');
    if (name.trim().isEmpty) errors.add('name is required');
    if (code != null && code.trim().isEmpty) {
      errors.add('code must be null or non-empty');
    }
    if (instructor != null && instructor.trim().isEmpty) {
      errors.add('instructor must be null or non-empty');
    }
    if (creditHours != null && creditHours <= 0) {
      errors.add('creditHours must be greater than zero');
    }
    if (!_hexColourPattern.hasMatch(color)) {
      errors.add('color must use #RRGGBB format');
    }
    if (updatedAt.isBefore(createdAt)) {
      errors.add('updatedAt cannot be before createdAt');
    }
    if (isArchived != (archivedAt != null)) {
      errors.add('archivedAt must be set only when the course is archived');
    }
    return errors;
  }

  // Converts the course to storage fields.
  Map<String, Object?> toMap({
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) {
    final map = <String, Object?>{
      'name': name,
      'code': code,
      'instructor': instructor,
      'creditHours': creditHours,
      'difficulty': difficulty.name,
      'color': color,
      'isArchived': isArchived,
      'createdAt': dateCodec.encode(createdAt),
      'updatedAt': dateCodec.encode(updatedAt),
      'archivedAt': archivedAt == null ? null : dateCodec.encode(archivedAt!),
    };
    return map;
  }

  // Creates an updated copy of the course.
  Course copyWith({
    String? id,
    String? name,
    Object? code = _unset,
    Object? instructor = _unset,
    Object? creditHours = _unset,
    CourseDifficulty? difficulty,
    String? color,
    bool? isArchived,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? archivedAt = _unset,
  }) => Course(
    id: id ?? this.id,
    name: name ?? this.name,
    code: identical(code, _unset) ? this.code : code as String?,
    instructor: identical(instructor, _unset)
        ? this.instructor
        : instructor as String?,
    creditHours: identical(creditHours, _unset)
        ? this.creditHours
        : creditHours as int?,
    difficulty: difficulty ?? this.difficulty,
    color: color ?? this.color,
    isArchived: isArchived ?? this.isArchived,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    archivedAt: identical(archivedAt, _unset)
        ? this.archivedAt
        : archivedAt as DateTime?,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Course &&
          id == other.id &&
          name == other.name &&
          code == other.code &&
          instructor == other.instructor &&
          creditHours == other.creditHours &&
          difficulty == other.difficulty &&
          color == other.color &&
          isArchived == other.isArchived &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt &&
          archivedAt == other.archivedAt;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    code,
    instructor,
    creditHours,
    difficulty,
    color,
    isArchived,
    createdAt,
    updatedAt,
    archivedAt,
  );
}
