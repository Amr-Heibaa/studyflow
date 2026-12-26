import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/statistics/domain/course_progress.dart';
import 'package:studyflow/models/models.dart';

import '../models/model_fixtures.dart';

void main() {
  AcademicTask task(
    String id, {
    String courseId = 'course-1',
    bool completed = false,
    bool deleted = false,
    int remainingMinutes = 180,
  }) => buildAcademicTask(
    id: id,
    status: completed
        ? AcademicTaskStatus.completed
        : AcademicTaskStatus.pending,
    completedAt: completed ? updatedAt : null,
    deletedAt: deleted ? updatedAt : null,
  ).copyWith(courseId: courseId, remainingMinutes: remainingMinutes);

  StudyLog log(
    String id,
    int minutes, {
    String courseId = 'course-1',
    String taskId = 'any-task',
  }) => StudyLog(
    id: id,
    taskId: taskId,
    courseId: courseId,
    studiedAt: createdAt,
    actualMinutes: minutes,
    method: StudyLogMethod.manual,
    createdAt: updatedAt,
  );

  test('counts completed tasks of this course over all its tasks', () {
    final progress = CourseProgress.of(
      'course-1',
      tasks: [
        task('1', completed: true, remainingMinutes: 0),
        task('2'),
        task('3'),
        task('other', courseId: 'course-2', completed: true),
      ],
      logs: const [],
    );
    expect(progress.completedTasks, 1);
    expect(progress.totalTasks, 3);
    expect(progress.completion, closeTo(1 / 3, 1e-9));
  });

  test('a deleted task counts in neither number', () {
    final progress = CourseProgress.of(
      'course-1',
      tasks: [
        task('1', completed: true),
        task('2', completed: true, deleted: true),
        task('3', deleted: true),
      ],
      logs: const [],
    );
    expect((progress.completedTasks, progress.totalTasks), (1, 1));
  });

  test('a course without tasks has no completion, not 0%', () {
    final progress = CourseProgress.of('course-1', tasks: const [], logs: []);
    expect(progress.totalTasks, 0);
    expect(progress.completion, isNull);
    expect(progress.studiedMinutes, 0);
  });

  test('study time comes only from this course\'s logs, never workload', () {
    final progress = CourseProgress.of(
      'course-1',
      // 180 estimated and 60 remaining is not 120 minutes of study.
      tasks: [task('1', remainingMinutes: 60)],
      logs: [
        log('a', 25),
        log('b', 50),
        log('c', 90, courseId: 'course-2'),
      ],
    );
    expect(progress.studiedMinutes, 75);
    expect(progress.completion, 0);
  });

  test('tasks without a completed one are 0%, unlike an empty course', () {
    final progress = CourseProgress.of(
      'course-1',
      tasks: [task('1'), task('2')],
      logs: const [],
    );
    expect((progress.totalTasks, progress.completion), (2, 0));
  });

  test('every type and status counts, also an overdue task', () {
    final tasks = [
      for (final type in AcademicTaskType.values)
        task(
          type.name,
          completed: type == AcademicTaskType.exam,
        ).copyWith(type: type),
      task('started').copyWith(status: AcademicTaskStatus.inProgress),
      buildAcademicTask(id: 'overdue', taskDeadline: DateTime.utc(2020)),
    ];
    final progress = CourseProgress.of(
      'course-1',
      tasks: tasks,
      logs: const [],
    );
    expect(progress.completedTasks, 1);
    expect(progress.totalTasks, AcademicTaskType.values.length + 2);
  });

  test('all tasks completed is 100%', () {
    final progress = CourseProgress.of(
      'course-1',
      tasks: [task('1', completed: true), task('2', completed: true)],
      logs: const [],
    );
    expect(progress.completion, 1);
  });

  test('logs of a deleted task still count as study time', () {
    final progress = CourseProgress.of(
      'course-1',
      tasks: [task('1', completed: true, deleted: true)],
      logs: [log('a', 40, taskId: '1')],
    );
    expect(progress.studiedMinutes, 40);
    expect(progress.completion, isNull);
  });

  // SFP-36 and SFP-37 call this once per course with the account's full lists.
  test('per-course results add up to the account totals', () {
    final tasks = [
      task('1', completed: true),
      task('2'),
      task('3', courseId: 'course-2', completed: true),
    ];
    final logs = [log('a', 25), log('b', 50, courseId: 'course-2')];
    final all = [
      for (final id in ['course-1', 'course-2'])
        CourseProgress.of(id, tasks: tasks, logs: logs),
    ];
    expect(all.fold(0, (sum, p) => sum + p.completedTasks), 2);
    expect(all.fold(0, (sum, p) => sum + p.totalTasks), 3);
    expect(all.fold(0, (sum, p) => sum + p.studiedMinutes), 75);
  });
}
