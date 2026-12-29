import '../../../core/utils/time_zone_converter.dart';
import '../../../models/academic_enums.dart';
import '../../../models/academic_task.dart';

/// Storage-agnostic values collected by S12 Add/Edit Task.
final class TaskFormInput {
  const TaskFormInput({
    required this.courseId,
    required this.title,
    required this.description,
    required this.type,
    required this.deadlineDate,
    required this.deadlineHour,
    required this.deadlineMinute,
    required this.timeZoneId,
    required this.priority,
    required this.estimatedMinutes,
    required this.status,
    this.isEditingCompleted = false,
    this.preservedDeadlineUtc,
  });

  final String courseId;
  final String title;
  final String description;
  final AcademicTaskType type;
  final DateTime? deadlineDate;
  final int? deadlineHour;
  final int? deadlineMinute;
  final String timeZoneId;
  final AcademicTaskPriority priority;
  final String estimatedMinutes;
  final AcademicTaskStatus status;
  final bool isEditingCompleted;
  final DateTime? preservedDeadlineUtc;

  // Returns errors for invalid task form values.
  Map<String, String> validate() {
    final errors = <String, String>{};
    if (courseId.trim().isEmpty) {
      errors['courseId'] = 'Choose an active course.';
    }
    if (title.trim().isEmpty) errors['title'] = 'Task title is required.';

    final estimate = int.tryParse(estimatedMinutes.trim());
    if (estimate == null || estimate <= 0) {
      errors['estimatedMinutes'] = 'Enter a positive number of minutes.';
    }
    if (status == AcademicTaskStatus.completed && !isEditingCompleted) {
      errors['status'] = 'Use the complete action to finish a task.';
    }

    if (preservedDeadlineUtc == null &&
        (deadlineDate == null ||
            deadlineHour == null ||
            deadlineMinute == null)) {
      errors['deadline'] = 'Choose the deadline date and time.';
    } else if (preservedDeadlineUtc == null) {
      try {
        _deadlineUtc;
      } on InvalidTimeZoneException {
        errors['deadline'] =
            'Your profile time zone is invalid. Update it before saving.';
      } on NonexistentLocalTimeException {
        errors['deadline'] = 'This time does not exist because the clock changes then. Choose another time.';
      } on AmbiguousLocalTimeException {
        errors['deadline'] = 'This time occurs twice because the clock changes then. Choose another time.';
      } on TimeZoneDatabaseNotInitializedException {
        errors['deadline'] =
            'Time zone data is unavailable. Restart the app and try again.';
      } on ArgumentError {
        errors['deadline'] = 'Choose a valid deadline date and time.';
      }
    }
    return errors;
  }

  // Creates a task from the form values.
  AcademicTask createTask({required String id, required DateTime now}) {
    _throwIfInvalid();
    final timestamp = now.toUtc();
    final estimate = int.parse(estimatedMinutes.trim());
    return AcademicTask(
      id: id,
      courseId: courseId.trim(),
      title: title.trim(),
      description: _optional(description),
      type: type,
      deadline: _deadlineUtc,
      priority: priority,
      estimatedMinutes: estimate,
      remainingMinutes: estimate,
      status: status,
      source: AcademicTaskSource.manual,
      createdAt: timestamp,
      updatedAt: timestamp,
    );
  }

  // Applies form changes to an existing task.
  AcademicTask updateTask(AcademicTask existing, {required DateTime now}) {
    _throwIfInvalid();
    return existing.copyWith(
      courseId: courseId.trim(),
      title: title.trim(),
      description: _optional(description),
      type: type,
      deadline: _deadlineUtc,
      priority: priority,
      estimatedMinutes: int.parse(estimatedMinutes.trim()),
      status: existing.status == AcademicTaskStatus.completed
          ? AcademicTaskStatus.completed
          : status,
      updatedAt: now.toUtc(),
    );
  }

  DateTime get _deadlineUtc {
    final preserved = preservedDeadlineUtc;
    if (preserved != null) return preserved.toUtc();
    final date = deadlineDate!;
    return TimeZoneConverter.localToUtc(
      timeZoneId: timeZoneId,
      year: date.year,
      month: date.month,
      day: date.day,
      hour: deadlineHour!,
      minute: deadlineMinute!,
    );
  }

  // Stops saving when the task form is invalid.
  void _throwIfInvalid() {
    final errors = validate();
    if (errors.isNotEmpty) throw TaskFormValidationException(errors);
  }

  // Converts blank optional text to null.
  static String? _optional(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

final class TaskFormValidationException implements Exception {
  const TaskFormValidationException(this.errors);

  final Map<String, String> errors;
}
