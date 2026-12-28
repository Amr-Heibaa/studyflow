import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/tasks/domain/task_form_input.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';

void main() {
  setUpAll(TimeZoneBootstrap.initialize);
  final now = DateTime.utc(2026, 12, 12, 10);
  final input = TaskFormInput(
    courseId: 'course-1',
    title: 'Algorithms quiz',
    description: '',
    type: AcademicTaskType.quiz,
    deadlineDate: DateTime(2026, 12, 20),
    deadlineHour: 12,
    deadlineMinute: 0,
    timeZoneId: 'Africa/Cairo',
    priority: AcademicTaskPriority.high,
    estimatedMinutes: '60',
    status: AcademicTaskStatus.pending,
  );

  test(
    'controller creates, updates, completes and soft deletes reactively',
    () async {
      final repository = FakeTaskRepository(now: () => now);
      addTearDown(repository.close);
      final container = ProviderContainer(
        overrides: [
          currentUidProvider.overrideWithValue('student-1'),
          taskRepositoryProvider.overrideWithValue(repository),
          taskClockProvider.overrideWithValue(FixedClock(now)),
        ],
      );
      addTearDown(container.dispose);

      expect(
        (await container
                .read(taskControllerProvider.notifier)
                .add(input, taskId: 'task-1'))
            .isSuccess,
        isTrue,
      );
      expect(repository.values.single.title, 'Algorithms quiz');

      final changed = TaskFormInput(
        courseId: 'course-1',
        title: 'Algorithms midterm quiz',
        description: '',
        type: AcademicTaskType.quiz,
        deadlineDate: DateTime(2026, 12, 20),
        deadlineHour: 12,
        deadlineMinute: 0,
        timeZoneId: 'Africa/Cairo',
        priority: AcademicTaskPriority.high,
        estimatedMinutes: '75',
        status: AcademicTaskStatus.inProgress,
      );
      await container
          .read(taskControllerProvider.notifier)
          .update(repository.values.single, changed);
      expect(repository.values.single.status, AcademicTaskStatus.inProgress);

      await container.read(taskControllerProvider.notifier).complete('task-1');
      expect(repository.values.single.status, AcademicTaskStatus.completed);
      await container.read(taskControllerProvider.notifier).delete('task-1');
      expect(repository.values.single.isDeleted, isTrue);
    },
  );

  test('combined title, course, type, status and priority filters match', () {
    const filter = TaskFilter(
      search: 'shared',
      courseId: 'course-1',
      type: AcademicTaskType.project,
      status: AcademicTaskStatus.pending,
      priority: AcademicTaskPriority.high,
    );
    final matching = buildAcademicTask();
    expect(filter.matches(matching), isTrue);
    expect(filter.matches(matching.copyWith(title: 'Unrelated')), isFalse);
    expect(
      filter.matches(matching.copyWith(priority: AcademicTaskPriority.low)),
      isFalse,
    );
  });

  test('filter state is reset when the authenticated UID changes', () {
    var uid = 'student-a';
    final container = ProviderContainer(
      overrides: [currentUidProvider.overrideWith((ref) => uid)],
    );
    addTearDown(container.dispose);

    container.read(taskFilterProvider.notifier).setSearch('quiz');
    expect(container.read(taskFilterProvider).search, 'quiz');
    uid = 'student-b';
    container.invalidate(currentUidProvider);
    expect(container.read(taskFilterProvider).search, isEmpty);
  });
}
