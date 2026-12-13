import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/tasks/data/task_repository_failure.dart';
import 'package:studyflow/models/models.dart';

import '../models/fake_repositories.dart';

void main() {
  final createdAt = DateTime.utc(2026, 12, 12, 8);
  final deadline = DateTime.utc(2026, 12, 15, 10, 30);
  final mutationTime = DateTime.utc(2026, 12, 12, 12);

  AcademicTask task({
    String id = 'task-1',
    DateTime? taskDeadline,
    int estimatedMinutes = 180,
    int remainingMinutes = 180,
  }) => AcademicTask(
    id: id,
    courseId: 'course-1',
    title: 'Database assignment',
    type: AcademicTaskType.assignment,
    deadline: taskDeadline ?? deadline,
    priority: AcademicTaskPriority.high,
    estimatedMinutes: estimatedMinutes,
    remainingMinutes: remainingMinutes,
    status: AcademicTaskStatus.pending,
    source: AcademicTaskSource.manual,
    createdAt: createdAt,
    updatedAt: createdAt,
  );

  test('overdue uses the exact deadline instant and excludes completion', () {
    final active = task();

    expect(active.isOverdueAt(deadline), isFalse);
    expect(
      active.isOverdueAt(deadline.add(const Duration(microseconds: 1))),
      isTrue,
    );
    expect(
      active
          .copyWith(status: AcademicTaskStatus.completed, completedAt: deadline)
          .isOverdueAt(deadline.add(const Duration(days: 1))),
      isFalse,
    );
  });

  test(
    'soft delete preserves history and completion clears schedulable workload',
    () async {
      final repository = FakeTaskRepository(
        now: () => mutationTime,
        seed: [task()],
      );
      addTearDown(repository.close);

      await repository.complete('task-1');
      final completed = repository.values.single;
      expect(completed.status, AcademicTaskStatus.completed);
      expect(completed.completedAt, mutationTime);
      expect(completed.remainingMinutes, 0);

      await repository.delete('task-1');
      expect(await repository.watchTasks().first, isEmpty);
      final historical = await repository
          .watchTasks(includeDeleted: true)
          .first;
      expect(historical.single.id, 'task-1');
      expect(historical.single.deletedAt, mutationTime);
      expect(historical.single.completedAt, mutationTime);
    },
  );

  test('model rejects invalid task duration', () {
    expect(
      () => task(estimatedMinutes: 0),
      throwsA(isA<ModelValidationException>()),
    );
    expect(
      () => task(remainingMinutes: -1),
      throwsA(isA<ModelValidationException>()),
    );
  });

  test('repository failures expose safe messages', () {
    expect(
      taskErrorMessage(
        const TaskRepositoryFailure(TaskRepositoryError.inactiveCourse),
      ),
      contains('active course'),
    );
    expect(
      taskErrorMessage(StateError('internal')),
      isNot(contains('internal')),
    );
  });
}
