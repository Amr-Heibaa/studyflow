import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/tasks/domain/task_form_input.dart';
import 'package:studyflow/models/models.dart';

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  TaskFormInput input({
    String courseId = 'course-1',
    String title = 'Algorithms assignment',
    String estimate = '90',
    String timeZone = 'Africa/Cairo',
    DateTime? date,
    int? hour = 18,
    int? minute = 30,
  }) => TaskFormInput(
    courseId: courseId,
    title: title,
    description: 'Solve the dynamic programming exercises.',
    type: AcademicTaskType.assignment,
    deadlineDate: date ?? DateTime(2026, 12, 20),
    deadlineHour: hour,
    deadlineMinute: minute,
    timeZoneId: timeZone,
    priority: AcademicTaskPriority.high,
    estimatedMinutes: estimate,
    status: AcademicTaskStatus.pending,
  );

  test('requires course, title, positive duration, date and time', () {
    final errors = const TaskFormInput(
      courseId: '',
      title: '  ',
      description: '',
      type: AcademicTaskType.assignment,
      deadlineDate: null,
      deadlineHour: null,
      deadlineMinute: null,
      timeZoneId: 'Africa/Cairo',
      priority: AcademicTaskPriority.medium,
      estimatedMinutes: '0',
      status: AcademicTaskStatus.pending,
    ).validate();

    expect(
      errors.keys,
      containsAll(['courseId', 'title', 'estimatedMinutes', 'deadline']),
    );
  });

  test('stores the entered Cairo wall-clock deadline as UTC', () {
    final task = input().createTask(
      id: 'task-1',
      now: DateTime.utc(2026, 12, 12, 10),
    );

    expect(task.deadline, DateTime.utc(2026, 12, 20, 16, 30));
    expect(task.estimatedMinutes, 90);
    expect(task.remainingMinutes, 90);
    expect(task.source, AcademicTaskSource.manual);
  });

  test('reports invalid, nonexistent and ambiguous profile-zone times', () {
    expect(
      input(timeZone: 'Invalid/Zone').validate()['deadline'],
      contains('invalid'),
    );
    expect(
      input(
        timeZone: 'America/New_York',
        date: DateTime(2026, 3, 8),
        hour: 2,
        minute: 30,
      ).validate()['deadline'],
      contains('does not exist'),
    );
    expect(
      input(
        timeZone: 'America/New_York',
        date: DateTime(2026, 11, 1),
        hour: 1,
        minute: 30,
      ).validate()['deadline'],
      contains('occurs twice'),
    );
  });

  test('completed metadata edit preserves an unchanged ambiguous instant', () {
    final firstOccurrence = DateTime.utc(2026, 11, 1, 5, 30);
    final existing = AcademicTask(
      id: 'completed-task',
      courseId: 'course-1',
      title: 'Completed task',
      type: AcademicTaskType.assignment,
      deadline: firstOccurrence,
      priority: AcademicTaskPriority.high,
      estimatedMinutes: 90,
      remainingMinutes: 0,
      status: AcademicTaskStatus.completed,
      source: AcademicTaskSource.manual,
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 11, 2),
      completedAt: DateTime.utc(2026, 10, 30),
    );
    final edit = TaskFormInput(
      courseId: existing.courseId,
      title: 'Renamed completed task',
      description: '',
      type: existing.type,
      deadlineDate: DateTime(2026, 11, 1),
      deadlineHour: 1,
      deadlineMinute: 30,
      timeZoneId: 'America/New_York',
      priority: existing.priority,
      estimatedMinutes: '120',
      status: AcademicTaskStatus.completed,
      isEditingCompleted: true,
      preservedDeadlineUtc: existing.deadline,
    );

    expect(edit.validate(), isEmpty);
    final updated = edit.updateTask(existing, now: DateTime.utc(2026, 11, 3));
    expect(updated.deadline, firstOccurrence);
    expect(updated.status, AcademicTaskStatus.completed);
    expect(updated.completedAt, existing.completedAt);
  });

  test('changed DST gap or repeated hour stays invalid', () {
    final ambiguous = input(
      timeZone: 'America/New_York',
      date: DateTime(2026, 11, 1),
      hour: 1,
      minute: 30,
    );
    final nonexistent = input(
      timeZone: 'America/New_York',
      date: DateTime(2026, 3, 8),
      hour: 2,
      minute: 30,
    );

    expect(ambiguous.validate()['deadline'], contains('occurs twice'));
    expect(nonexistent.validate()['deadline'], contains('does not exist'));
  });
}
