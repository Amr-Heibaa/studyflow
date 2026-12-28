import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/study_tracking/data/in_memory_study_log_repository.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository_failure.dart';
import 'package:studyflow/models/models.dart';

import 'fake_study_log_repository.dart';

StudyLog _log({
  required String id,
  String? sessionId,
  String taskId = 'task-1',
  required DateTime studiedAt,
}) => StudyLog(
  id: id,
  taskId: taskId,
  courseId: 'course-1',
  sessionId: sessionId,
  studiedAt: studiedAt,
  actualMinutes: 25,
  method: sessionId == null ? StudyLogMethod.manual : StudyLogMethod.timer,
  createdAt: studiedAt,
);

void main() {
  group('StudyLogRepository contract (fake)', () {
    late FakeStudyLogRepository repository;

    setUp(() => repository = FakeStudyLogRepository());
    tearDown(() => repository.close());

    test('recording the same session twice stores one log', () async {
      final log = _log(
        id: StudyLog.idForSession('s-1'),
        sessionId: 's-1',
        studiedAt: DateTime.utc(2026, 12, 8, 10),
      );

      final first = await repository.recordStudySession(log);
      final second = await repository.recordStudySession(log);

      expect(first, StudyLogWriteResult.recorded);
      expect(second, StudyLogWriteResult.alreadyRecorded);
      expect(repository.values, [log]);
      expect(repository.recordCalls, 2);
    });

    test('a retried standalone save with the same ID is a no-op', () async {
      final log = _log(
        id: 'manual-1',
        studiedAt: DateTime.utc(2026, 12, 8, 10),
      );

      await repository.recordStudySession(log);
      final retry = await repository.recordStudySession(log);

      expect(retry, StudyLogWriteResult.alreadyRecorded);
      expect(repository.values, hasLength(1));
    });

    test('watchLogs filters by range and task and stays sorted', () async {
      final early = _log(id: 'b', studiedAt: DateTime.utc(2026, 12, 7, 9));
      final middle = _log(id: 'a', studiedAt: DateTime.utc(2026, 12, 8, 9));
      final otherTask = _log(
        id: 'c',
        taskId: 'task-2',
        studiedAt: DateTime.utc(2026, 12, 8, 12),
      );
      final latest = _log(id: 'd', studiedAt: DateTime.utc(2026, 12, 9));

      repository = FakeStudyLogRepository(
        seed: [latest, otherTask, middle, early],
      );

      expect(await repository.watchLogs().first, [
        early,
        middle,
        otherTask,
        latest,
      ]);
      expect(
        await repository
            .watchLogs(
              from: DateTime.utc(2026, 12, 8),
              until: DateTime.utc(2026, 12, 9),
            )
            .first,
        [middle, otherTask],
        reason: 'from is inclusive, until is exclusive',
      );
      expect(await repository.watchLogs(taskId: 'task-2').first, [otherTask]);
    });

    test('watchLogs emits new logs', () async {
      final log = _log(id: 'new', studiedAt: DateTime.utc(2026, 12, 8));
      final emissions = repository.watchLogs().take(2).toList();

      await repository.recordStudySession(log);

      expect(await emissions, [
        <StudyLog>[],
        [log],
      ]);
    });
  });

  group('InMemoryStudyLogRepository minute limits (SFP-59, D-053)', () {
    test('refuses a manual log over 600 minutes and stores nothing', () async {
      final repository = InMemoryStudyLogRepository();
      addTearDown(repository.close);
      final at = DateTime.utc(2026, 12, 8, 10);
      final log = StudyLog(
        id: 'too-long',
        taskId: 'task-1',
        courseId: 'course-1',
        studiedAt: at,
        actualMinutes: 601,
        method: StudyLogMethod.manual,
        createdAt: at,
      );

      await expectLater(
        repository.recordStudySession(log),
        throwsA(
          isA<StudyLogRepositoryFailure>().having(
            (failure) => failure.code,
            'code',
            StudyLogRepositoryError.minutesOutOfRange,
          ),
        ),
      );
      expect(await repository.watchLogs().first, isEmpty);
    });
  });
}
