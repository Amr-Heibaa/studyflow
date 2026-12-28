import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/scanner/providers/task_review_providers.dart';
import 'package:studyflow/features/tasks/data/task_repository.dart';
import 'package:studyflow/features/tasks/data/task_repository_failure.dart';
import 'package:studyflow/features/tasks/domain/task_form_input.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

/// Saving one reviewed scan when the answer of a write is lost and the stored
/// task may have changed elsewhere in the meantime.
void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  late Map<String, _Store> stores;
  late ProviderContainer container;
  late TaskReviewController controller;
  _Store store() => stores['student-1']!;
  AcademicTask stored() => store().tasks.values.single;

  setUp(() {
    stores = {'student-1': _Store(), 'student-2': _Store()};
    var ids = 0;
    container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWith((ref) => ref.watch(_uid)),
        taskRepositoryProvider.overrideWith(
          (ref) => stores[ref.watch(currentUidProvider)]!,
        ),
        taskClockProvider.overrideWithValue(
          FixedClock(DateTime.utc(2026, 12, 12)),
        ),
        taskIdGeneratorProvider.overrideWithValue(() => 'scan-${++ids}'),
      ],
    );
    addTearDown(container.dispose);
    container.listen(taskReviewControllerProvider, (_, _) {});
    controller = container.read(taskReviewControllerProvider.notifier);
  });

  /// Stores the task, but the answer is lost.
  Future<void> loseAnswer(TaskFormInput input) async {
    store().loseAnswers = 1;
    expect(await controller.save(input), isFalse);
    expect(store().tasks, hasLength(1));
    expect(store().revision, 1);
  }

  void changeElsewhere(AcademicTask Function(AcademicTask) change) =>
      store().tasks.update('scan-1', change);

  test('an unchanged retry writes nothing and keeps outside changes', () async {
    await loseAnswer(_input());
    changeElsewhere((task) => task.copyWith(title: 'Renamed elsewhere'));
    expect(await controller.save(_input()), isTrue);
    expect(stored().title, 'Renamed elsewhere');
    expect(store().revision, 1);
  });

  test('an edited retry changes only the edited fields', () async {
    await loseAnswer(_input());
    changeElsewhere(
      (task) => task.copyWith(
        status: AcademicTaskStatus.inProgress,
        remainingMinutes: 40,
        priority: AcademicTaskPriority.high,
        courseId: 'moved',
        description: 'Added elsewhere',
      ),
    );
    expect(await controller.save(_input(title: 'Edited')), isTrue);
    final task = stored();
    expect(task.id, 'scan-1');
    expect(task.title, 'Edited');
    expect(task.status, AcademicTaskStatus.inProgress);
    expect(task.remainingMinutes, 40);
    expect(task.priority, AcademicTaskPriority.high);
    expect(task.courseId, 'moved');
    expect(task.description, 'Added elsewhere');
    expect(task.source, AcademicTaskSource.ocr);
    expect(store().revision, 2);
  });

  test('a new estimate keeps the studied minutes (D-036)', () async {
    await loseAnswer(_input());
    changeElsewhere((task) => task.copyWith(remainingMinutes: 40));
    expect(await controller.save(_input(estimate: '90')), isTrue);
    expect(stored().estimatedMinutes, 90);
    expect(stored().remainingMinutes, 70);
  });

  test('a completed task stays completed (D-039)', () async {
    await loseAnswer(_input());
    final completedAt = DateTime.utc(2026, 12, 13);
    changeElsewhere(
      (task) => task.copyWith(
        status: AcademicTaskStatus.completed,
        completedAt: completedAt,
        remainingMinutes: 0,
      ),
    );
    expect(await controller.save(_input(title: 'Edited')), isTrue);
    expect(stored().status, AcademicTaskStatus.completed);
    expect(stored().completedAt, completedAt);
    expect(stored().remainingMinutes, 0);
  });

  test('an edit that already landed is not written again', () async {
    await loseAnswer(_input());
    store().loseAnswers = 1;
    expect(await controller.save(_input(title: 'Edited')), isFalse);
    expect(stored().title, 'Edited');
    expect(store().revision, 2);

    expect(await controller.save(_input(title: 'Edited')), isTrue);
    expect(store().revision, 2);
    expect(store().tasks.keys, ['scan-1']);
  });

  test('undoing an edit that landed restores the first value', () async {
    await loseAnswer(_input());
    store().loseAnswers = 1;
    expect(await controller.save(_input(title: 'Edited')), isFalse);
    expect(await controller.save(_input()), isTrue);
    expect(stored().title, 'Quiz 1');
  });

  test('a task deleted elsewhere is not brought back', () async {
    await loseAnswer(_input());
    changeElsewhere(
      (task) => task.copyWith(deletedAt: DateTime.utc(2026, 12, 13)),
    );
    expect(await controller.save(_input(title: 'Edited')), isFalse);
    expect(stored().isDeleted, isTrue);
    expect(stored().title, 'Quiz 1');
    expect(store().revision, 1);
  });

  test('another account starts a new task and never retries the old', () async {
    await loseAnswer(_input());
    container.read(_uid.notifier).set('student-2');
    container.read(taskReviewControllerProvider); // Rebuilds it.
    expect(controller.mayBeSaved, isFalse);
    expect(await controller.save(_input(title: 'Mine')), isTrue);
    expect(stores['student-2']!.tasks.keys, ['scan-2']);
    expect(stored().title, 'Quiz 1');
    expect(store().revision, 1);
  });

  test('a tap that races the account change saves nothing', () async {
    await loseAnswer(_input());
    container.read(_uid.notifier).set('student-2');
    final raced = controller.save(_input(title: 'Edited'));
    expect(await raced, isFalse);
    expect(stores['student-2']!.tasks, isEmpty);
    expect(stored().title, 'Quiz 1');
  });

  test('a late answer does not reach the next account', () async {
    store().gate = Completer();
    final late = controller.save(_input());
    container.read(_uid.notifier).set('student-2');
    store().loseAnswers = 1;
    store().gate!.complete();
    expect(await late, isFalse);
    expect(controller.mayBeSaved, isFalse);
    expect(container.read(taskReviewControllerProvider).hasError, isFalse);
    expect(await controller.save(_input(title: 'Mine')), isTrue);
    expect(stores['student-2']!.tasks, hasLength(1));
  });
}

final _uid = NotifierProvider<_Uid, String>(_Uid.new);

class _Uid extends Notifier<String> {
  @override
  String build() => 'student-1';
  void set(String uid) => state = uid;
}

TaskFormInput _input({String title = 'Quiz 1', String estimate = '60'}) =>
    TaskFormInput(
      courseId: 'course-1',
      title: title,
      description: '',
      type: AcademicTaskType.quiz,
      deadlineDate: DateTime(2027, 1, 14),
      deadlineHour: 10,
      deadlineMinute: 0,
      timeZoneId: 'Africa/Cairo',
      priority: AcademicTaskPriority.medium,
      estimatedMinutes: estimate,
      status: AcademicTaskStatus.pending,
    );

/// One student's tasks with the write rules of `FirebaseTaskRepository`
/// (D-036, D-039). The real one is covered by `scan_task_emulator_test`.
class _Store implements TaskRepository {
  final tasks = <String, AcademicTask>{};
  int revision = 0;
  int loseAnswers = 0;
  Completer<void>? gate;

  Future<void> _commit(AcademicTask task) async {
    await gate?.future;
    tasks[task.id] = task;
    revision++;
    if (loseAnswers == 0) return;
    loseAnswers--;
    throw const TaskRepositoryFailure(TaskRepositoryError.unavailable);
  }

  @override
  Future<void> add(AcademicTask task) async {
    if (tasks.containsKey(task.id)) {
      throw const TaskRepositoryFailure(TaskRepositoryError.alreadyExists);
    }
    await _commit(task);
  }

  @override
  Future<void> update(AcademicTask task) async {
    final current = tasks[task.id]!;
    if (current.isDeleted) {
      throw const TaskRepositoryFailure(TaskRepositoryError.deletedTask);
    }
    final completed = current.status == AcademicTaskStatus.completed;
    if (!completed && task.status == AcademicTaskStatus.completed) {
      throw const TaskRepositoryFailure(TaskRepositoryError.invalidData);
    }
    final spent = current.estimatedMinutes - current.remainingMinutes;
    await _commit(
      task.copyWith(
        remainingMinutes: completed
            ? 0
            : task.estimatedMinutes == current.estimatedMinutes
            ? current.remainingMinutes
            : math.max(0, task.estimatedMinutes - spent),
        status: completed ? AcademicTaskStatus.completed : task.status,
        source: current.source,
        createdAt: current.createdAt,
        completedAt: current.completedAt,
      ),
    );
  }

  @override
  Stream<List<AcademicTask>> watchTasks({bool includeDeleted = false}) =>
      Stream.value([
        for (final task in tasks.values)
          if (includeDeleted || !task.isDeleted) task,
      ]);

  @override
  Future<void> delete(String taskId) => throw UnimplementedError();

  @override
  Future<void> complete(String taskId) => throw UnimplementedError();
}
