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

  StudyLog log(String id, int minutes, {String courseId = 'course-1'}) =>
      StudyLog(
        id: id,
        taskId: 'any-task',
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
}
