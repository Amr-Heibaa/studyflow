import 'academic_enums.dart';
import 'model_date_codec.dart';
import 'model_parsing.dart';
import 'model_validation_exception.dart';

const _unset = Object();

/// A student's academic task stored under `users/{uid}/tasks/{taskId}`.
final class AcademicTask {
  // Creates a validated task.
  factory AcademicTask({
    required String id,
    required String courseId,
    required String title,
    String? description,
    required AcademicTaskType type,
    required DateTime deadline,
    required AcademicTaskPriority priority,
    required int estimatedMinutes,
    required int remainingMinutes,
    required AcademicTaskStatus status,
    required AcademicTaskSource source,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? completedAt,
    DateTime? deletedAt,
  }) {
    final errors = validateFields(
      id: id,
      courseId: courseId,
      title: title,
      description: description,
      estimatedMinutes: estimatedMinutes,
      remainingMinutes: remainingMinutes,
      status: status,
      createdAt: createdAt,
      updatedAt: updatedAt,
      completedAt: completedAt,
    );
    if (errors.isNotEmpty) {
      throw ModelValidationException('AcademicTask', List.unmodifiable(errors));
    }
    return AcademicTask._(
      id: id,
      courseId: courseId,
      title: title,
      description: description,
      type: type,
      deadline: deadline.toUtc(),
      priority: priority,
      estimatedMinutes: estimatedMinutes,
      remainingMinutes: remainingMinutes,
      status: status,
      source: source,
      createdAt: createdAt.toUtc(),
      updatedAt: updatedAt.toUtc(),
      completedAt: completedAt?.toUtc(),
      deletedAt: deletedAt?.toUtc(),
    );
  }

  const AcademicTask._({
    required this.id,
    required this.courseId,
    required this.title,
    required this.description,
    required this.type,
    required this.deadline,
    required this.priority,
    required this.estimatedMinutes,
    required this.remainingMinutes,
    required this.status,
    required this.source,
    required this.createdAt,
    required this.updatedAt,
    required this.completedAt,
    required this.deletedAt,
  });

  // Reads a task from stored fields.
  factory AcademicTask.fromMap({
    required String id,
    required Map<String, Object?> map,
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) => AcademicTask(
    id: id,
    courseId: readString(map, 'courseId'),
    title: readString(map, 'title'),
    description: readOptionalString(map, 'description'),
    type: readEnum(map, 'type', AcademicTaskType.values),
    deadline: readDateTime(map, 'deadline', dateCodec),
    priority: readEnum(map, 'priority', AcademicTaskPriority.values),
    estimatedMinutes: readInt(map, 'estimatedMinutes'),
    remainingMinutes: readInt(map, 'remainingMinutes'),
    status: readEnum(map, 'status', AcademicTaskStatus.values),
    source: readEnum(map, 'source', AcademicTaskSource.values),
    createdAt: readDateTime(map, 'createdAt', dateCodec),
    updatedAt: readDateTime(map, 'updatedAt', dateCodec),
    completedAt: readOptionalDateTime(map, 'completedAt', dateCodec),
    deletedAt: readOptionalDateTime(map, 'deletedAt', dateCodec),
  );

  final String id;
  final String courseId;
  final String title;
  final String? description;
  final AcademicTaskType type;
  final DateTime deadline;
  final AcademicTaskPriority priority;
  final int estimatedMinutes;
  final int remainingMinutes;
  final AcademicTaskStatus status;
  final AcademicTaskSource source;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  /// Whether this active-status task is past its deadline (D-025).
  bool isOverdueAt(DateTime now) =>
      status != AcademicTaskStatus.completed && now.toUtc().isAfter(deadline);

  // Checks the task fields for invalid values.
  static List<String> validateFields({
    required String id,
    required String courseId,
    required String title,
    String? description,
    required int estimatedMinutes,
    required int remainingMinutes,
    required AcademicTaskStatus status,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? completedAt,
  }) {
    final errors = <String>[];
    if (id.trim().isEmpty) errors.add('id is required');
    if (courseId.trim().isEmpty) errors.add('courseId is required');
    if (title.trim().isEmpty) errors.add('title is required');
    if (description != null && description.trim().isEmpty) {
      errors.add('description must be null or non-empty');
    }
    if (estimatedMinutes <= 0) {
      errors.add('estimatedMinutes must be greater than zero');
    }
    if (remainingMinutes < 0) {
      errors.add('remainingMinutes cannot be negative');
    }
    if ((status == AcademicTaskStatus.completed) != (completedAt != null)) {
      errors.add('completedAt must be set only when the task is completed');
    }
    if (updatedAt.isBefore(createdAt)) {
      errors.add('updatedAt cannot be before createdAt');
    }
    return errors;
  }

  // Converts the task to storage fields.
  Map<String, Object?> toMap({
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) {
    final map = <String, Object?>{
      'courseId': courseId,
      'title': title,
      'description': description,
      'type': type.name,
      'deadline': dateCodec.encode(deadline),
      'priority': priority.name,
      'estimatedMinutes': estimatedMinutes,
      'remainingMinutes': remainingMinutes,
      'status': status.name,
      'source': source.name,
      'createdAt': dateCodec.encode(createdAt),
      'updatedAt': dateCodec.encode(updatedAt),
      'completedAt': completedAt == null
          ? null
          : dateCodec.encode(completedAt!),
      'deletedAt': deletedAt == null ? null : dateCodec.encode(deletedAt!),
    };
    return map;
  }

  // Creates an updated copy of the task.
  AcademicTask copyWith({
    String? id,
    String? courseId,
    String? title,
    Object? description = _unset,
    AcademicTaskType? type,
    DateTime? deadline,
    AcademicTaskPriority? priority,
    int? estimatedMinutes,
    int? remainingMinutes,
    AcademicTaskStatus? status,
    AcademicTaskSource? source,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? completedAt = _unset,
    Object? deletedAt = _unset,
  }) => AcademicTask(
    id: id ?? this.id,
    courseId: courseId ?? this.courseId,
    title: title ?? this.title,
    description: identical(description, _unset)
        ? this.description
        : description as String?,
    type: type ?? this.type,
    deadline: deadline ?? this.deadline,
    priority: priority ?? this.priority,
    estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
    remainingMinutes: remainingMinutes ?? this.remainingMinutes,
    status: status ?? this.status,
    source: source ?? this.source,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    completedAt: identical(completedAt, _unset)
        ? this.completedAt
        : completedAt as DateTime?,
    deletedAt: identical(deletedAt, _unset)
        ? this.deletedAt
        : deletedAt as DateTime?,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AcademicTask &&
          id == other.id &&
          courseId == other.courseId &&
          title == other.title &&
          description == other.description &&
          type == other.type &&
          deadline == other.deadline &&
          priority == other.priority &&
          estimatedMinutes == other.estimatedMinutes &&
          remainingMinutes == other.remainingMinutes &&
          status == other.status &&
          source == other.source &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt &&
          completedAt == other.completedAt &&
          deletedAt == other.deletedAt;

  @override
  int get hashCode => Object.hash(
    id,
    courseId,
    title,
    description,
    type,
    deadline,
    priority,
    estimatedMinutes,
    remainingMinutes,
    status,
    source,
    createdAt,
    updatedAt,
    completedAt,
    deletedAt,
  );
}
