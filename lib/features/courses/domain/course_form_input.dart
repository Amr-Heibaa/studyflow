import '../../../models/academic_enums.dart';
import '../../../models/course.dart';
import 'course_colors.dart';

/// Validated, storage-agnostic input from the add/edit course form.
final class CourseFormInput {
  const CourseFormInput({
    required this.name,
    required this.code,
    required this.instructor,
    required this.creditHours,
    required this.difficulty,
    required this.color,
  });

  final String name;
  final String code;
  final String instructor;
  final String creditHours;
  final CourseDifficulty difficulty;
  final String color;

  /// Field errors keyed by the form field name.
  Map<String, String> validate() {
    final errors = <String, String>{};
    if (name.trim().isEmpty) {
      errors['name'] = 'Course name is required.';
    }

    final hours = creditHours.trim();
    if (hours.isNotEmpty) {
      final parsed = int.tryParse(hours);
      if (parsed == null || parsed <= 0) {
        errors['creditHours'] = 'Enter a positive whole number.';
      }
    }

    if (!courseColorPattern.hasMatch(color)) {
      errors['color'] = 'Choose a valid course color.';
    }
    return errors;
  }

  // Creates a course from the form values.
  Course createCourse({required String id, required DateTime now}) {
    _throwIfInvalid();
    final timestamp = now.toUtc();
    return Course(
      id: id,
      name: name.trim(),
      code: _optional(code),
      instructor: _optional(instructor),
      creditHours: _creditHours,
      difficulty: difficulty,
      color: color.toUpperCase(),
      isArchived: false,
      createdAt: timestamp,
      updatedAt: timestamp,
    );
  }

  // Applies form changes to an existing course.
  Course updateCourse(Course existing, {required DateTime now}) {
    _throwIfInvalid();
    return existing.copyWith(
      name: name.trim(),
      code: _optional(code),
      instructor: _optional(instructor),
      creditHours: _creditHours,
      difficulty: difficulty,
      color: color.toUpperCase(),
      updatedAt: now.toUtc(),
    );
  }

  int? get _creditHours {
    final value = creditHours.trim();
    return value.isEmpty ? null : int.parse(value);
  }

  // Stops saving when form input is invalid.
  void _throwIfInvalid() {
    final errors = validate();
    if (errors.isNotEmpty) {
      throw CourseFormValidationException(errors);
    }
  }

  // Converts blank optional text to null.
  static String? _optional(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

final class CourseFormValidationException implements Exception {
  const CourseFormValidationException(this.errors);

  final Map<String, String> errors;
}
