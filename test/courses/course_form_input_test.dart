import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/courses/domain/course_form_input.dart';
import 'package:studyflow/models/models.dart';

void main() {
  const valid = CourseFormInput(
    name: '  Data Structures  ',
    code: '  CSC220 ',
    instructor: '  Dr. Ada  ',
    creditHours: '3',
    difficulty: CourseDifficulty.hard,
    color: '#635bdb',
  );
  final now = DateTime.utc(2026, 12, 10, 9);

  test('normalizes valid input and builds an active course', () {
    final course = valid.createCourse(id: 'course-1', now: now);

    expect(course.name, 'Data Structures');
    expect(course.code, 'CSC220');
    expect(course.instructor, 'Dr. Ada');
    expect(course.creditHours, 3);
    expect(course.difficulty, CourseDifficulty.hard);
    expect(course.color, '#635BDB');
    expect(course.isArchived, isFalse);
    expect(course.createdAt, now);
    expect(course.updatedAt, now);
  });

  test('blank optional values become null', () {
    final course = const CourseFormInput(
      name: 'Algorithms',
      code: ' ',
      instructor: '',
      creditHours: '  ',
      difficulty: CourseDifficulty.medium,
      color: '#0369A1',
    ).createCourse(id: 'course-2', now: now);

    expect(course.code, isNull);
    expect(course.instructor, isNull);
    expect(course.creditHours, isNull);
  });

  test('rejects missing name, invalid hours and invalid color', () {
    const input = CourseFormInput(
      name: ' ',
      code: '',
      instructor: '',
      creditHours: '2.5',
      difficulty: CourseDifficulty.easy,
      color: '#FFF',
    );

    expect(
      input.validate().keys,
      containsAll(['name', 'creditHours', 'color']),
    );
    expect(
      () => input.createCourse(id: 'course-3', now: now),
      throwsA(isA<CourseFormValidationException>()),
    );
  });

  test('update preserves identity, creation and archive history', () {
    final archivedAt = now.subtract(const Duration(days: 1));
    final existing = Course(
      id: 'course-1',
      name: 'Old name',
      difficulty: CourseDifficulty.easy,
      color: '#475569',
      isArchived: true,
      createdAt: now.subtract(const Duration(days: 10)),
      updatedAt: archivedAt,
      archivedAt: archivedAt,
    );

    final updated = valid.updateCourse(
      existing,
      now: now.add(const Duration(hours: 1)),
    );

    expect(updated.id, existing.id);
    expect(updated.createdAt, existing.createdAt);
    expect(updated.isArchived, isTrue);
    expect(updated.archivedAt, archivedAt);
    expect(updated.name, 'Data Structures');
  });
}
