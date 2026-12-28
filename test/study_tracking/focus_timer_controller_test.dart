import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/features/study_tracking/providers/study_tracking_providers.dart';
import 'package:studyflow/models/models.dart';

import 'fake_study_log_repository.dart';
import 'study_tracking_test_support.dart';

const _target = FocusTimerTarget(
  taskId: 'task-1',
  courseId: 'course-1',
  minutes: 50,
);

void main() {
  late MutableClock clock;
  late int generatedIds;

  setUp(() {
    clock = MutableClock(DateTime.utc(2026, 12, 16, 10));
    generatedIds = 0;
  });

  ProviderContainer containerWith(StudyLogRepository repository) {
    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('student-1'),
        studyTrackingClockProvider.overrideWithValue(clock),
        studyLogIdGeneratorProvider.overrideWithValue(
          () => 'log-${++generatedIds}',
        ),
        studyLogRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    // Keep the auto-dispose timer alive for the whole test.
    container.listen(focusTimerControllerProvider(_target), (_, _) {});
    return container;
  }

  FocusTimerController controllerOf(ProviderContainer container) =>
      container.read(focusTimerControllerProvider(_target).notifier);

  FocusTimerView viewOf(ProviderContainer container) =>
      container.read(focusTimerControllerProvider(_target));

  test('explicit finish records exactly one timer log', () async {
    final repository = FakeStudyLogRepository();
    addTearDown(repository.close);
    final container = containerWith(repository);
    final controller = controllerOf(container);

    controller.start();
    clock.advance(const Duration(minutes: 20));
    controller.pause();
    clock.advance(const Duration(minutes: 30)); // paused: not counted
    controller.resume();
    clock.advance(const Duration(minutes: 5));

    expect(await controller.finish(), FocusFinishOutcome.recorded);
    expect(await controller.finish(), FocusFinishOutcome.alreadyRecorded);

    expect(repository.recordCalls, 1);
    final log = repository.values.single;
    expect(log.id, 'log-1');
    expect(log.taskId, 'task-1');
    expect(log.courseId, 'course-1');
    expect(log.actualMinutes, 25);
    expect(log.method, StudyLogMethod.timer);
    expect(log.sessionId, isNull);
    expect(log.studiedAt, clock.now());
    expect(viewOf(container).timer.isFinished, isTrue);
    expect(viewOf(container).loggedMinutes, 25);
  });

  test('a second finish while saving sends nothing', () async {
    final repository = GatedStudyLogRepository();
    final container = containerWith(repository);
    final controller = controllerOf(container);
    controller.start();
    clock.advance(const Duration(minutes: 10));

    final first = controller.finish();
    final second = await controller.finish();
    expect(second, FocusFinishOutcome.busy);
    expect(viewOf(container).saving, isTrue);

    repository.release();
    expect(await first, FocusFinishOutcome.recorded);
    expect(repository.calls, 1);
    expect(repository.stored, hasLength(1));
  });

  test('a failed save keeps the time and a retry reuses the log ID', () async {
    final repository = GatedStudyLogRepository();
    final container = containerWith(repository);
    final controller = controllerOf(container);
    controller.start();
    clock.advance(const Duration(minutes: 15));

    final failed = controller.finish();
    repository.fail();
    expect(await failed, FocusFinishOutcome.failed);
    expect(viewOf(container).timer.isPaused, isTrue);
    expect(viewOf(container).saving, isFalse);

    final retry = controller.finish();
    repository.release();
    expect(await retry, FocusFinishOutcome.recorded);
    expect(repository.stored.single.id, 'log-1');
    expect(repository.stored.single.actualMinutes, 15);
    expect(generatedIds, 1);
  });

  test('under one minute logs nothing and stays paused', () async {
    final repository = FakeStudyLogRepository();
    addTearDown(repository.close);
    final container = containerWith(repository);
    final controller = controllerOf(container);
    controller.start();
    clock.advance(const Duration(seconds: 20));

    expect(await controller.finish(), FocusFinishOutcome.tooShort);
    expect(repository.recordCalls, 0);
    expect(viewOf(container).timer.isPaused, isTrue);
  });

  test('over 1440 minutes logs nothing and stays paused (D-053)', () async {
    final repository = FakeStudyLogRepository();
    addTearDown(repository.close);
    final container = containerWith(repository);
    final controller = controllerOf(container);
    controller.start();
    clock.advance(const Duration(minutes: 1441));

    expect(await controller.finish(), FocusFinishOutcome.tooLong);
    expect(repository.recordCalls, 0);
    expect(viewOf(container).timer.isPaused, isTrue);
    expect(viewOf(container).timer.isFinished, isFalse);
  });

  test('exactly 1440 minutes is still one timer log', () async {
    final repository = FakeStudyLogRepository();
    addTearDown(repository.close);
    final container = containerWith(repository);
    final controller = controllerOf(container);
    controller.start();
    clock.advance(const Duration(minutes: 1440));

    expect(await controller.finish(), FocusFinishOutcome.recorded);
    expect(repository.values.single.actualMinutes, 1440);
  });

  test('finishing a timer that never started logs nothing', () async {
    final repository = FakeStudyLogRepository();
    addTearDown(repository.close);
    final container = containerWith(repository);

    expect(await controllerOf(container).finish(), FocusFinishOutcome.tooShort);
    expect(repository.recordCalls, 0);
  });

  test('discarding (disposing) a running timer records nothing', () async {
    final repository = FakeStudyLogRepository();
    addTearDown(repository.close);
    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('student-1'),
        studyTrackingClockProvider.overrideWithValue(clock),
        studyLogRepositoryProvider.overrideWithValue(repository),
      ],
    );
    final subscription = container.listen(
      focusTimerControllerProvider(_target),
      (_, _) {},
    );
    container.read(focusTimerControllerProvider(_target).notifier).start();
    clock.advance(const Duration(minutes: 30));

    subscription.close();
    container.dispose();

    expect(repository.recordCalls, 0);
  });
}
