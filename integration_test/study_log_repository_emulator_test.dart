// SFP-31 (SF-027): FirebaseStudyLogRepository "Record study" transaction
// against the local Firebase Emulator Suite. SFP-53 adds the concurrency
// regressions: whichever transaction Firestore retries, the asserted end
// state is the same, so the tests are deterministic. Synthetic accounts only; never
// runs against the cloud.
//
// SFP-59 (D-053): the rules accept a log's createdAt only within five
// minutes of the server time, so logs are stamped with the real time when
// they are built (manual: studied 30 min earlier; timer: when it finished).
//
// Run with Auth + Firestore emulators and an Android emulator connected:
//   flutter test integration_test/study_log_repository_emulator_test.dart

library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firestore_date_codec.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/courses/data/firebase_course_repository.dart';
import 'package:studyflow/features/study_tracking/data/firebase_study_log_repository.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository_failure.dart';
import 'package:studyflow/features/tasks/data/firebase_task_repository.dart';
import 'package:studyflow/models/models.dart';

import 'support/emulator_fixture_batch.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseFirestore db;
  late FirebaseAuthRepository authRepository;
  final run = DateTime.now().microsecondsSinceEpoch;
  var sequence = 0;
  String email() => 'sfp31-$run-${sequence++}@example.test';
  const password = 'Password1';
  final createdAt = DateTime.utc(2026, 12, 20, 8);
  final now = DateTime.utc(2026, 12, 20, 12);
  final clock = FixedClock(now);

  setUpAll(() async {
    final environment = await FirebaseBootstrap.initialize();
    expect(environment.usesEmulator, isTrue, reason: 'must never hit cloud');
    db = FirebaseFirestore.instance;
    authRepository = FirebaseAuthRepository(
      auth: FirebaseAuth.instance,
      firestore: db,
    );
  });

  tearDown(() => authRepository.logout());

  DocumentReference<Map<String, dynamic>> userDoc(String uid) =>
      db.collection('users').doc(uid);

  Future<int> inputRevision(String uid) async {
    final state = await userDoc(uid)
        .collection('plannerState')
        .doc('current')
        .get();
    return state.data()!['inputRevision'] as int;
  }

  Future<Map<String, dynamic>> taskData(String uid, String taskId) async =>
      (await userDoc(uid).collection('tasks').doc(taskId).get()).data()!;

  Future<int> logCount(String uid) async =>
      (await userDoc(uid).collection('studyLogs').get()).docs.length;

  /// A signed-up student with one course and one task of 60 minutes.
  Future<
    ({
      String uid,
      FirebaseStudyLogRepository logs,
      FirebaseTaskRepository tasks,
    })
  >
  student({int remainingMinutes = 60}) async {
    final user = await authRepository.register(
      fullName: 'Log Owner',
      email: email(),
      password: password,
    );
    final courses = FirebaseCourseRepository(db, clock, uid: user.uid);
    final tasks = FirebaseTaskRepository(db, clock, uid: user.uid);
    await courses.add(
      Course(
        id: 'course-1',
        name: 'Mobile Development',
        difficulty: CourseDifficulty.medium,
        color: '#635BDB',
        isArchived: false,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    );
    await tasks.add(
      AcademicTask(
        id: 'task-1',
        courseId: 'course-1',
        title: 'Firebase lab',
        type: AcademicTaskType.assignment,
        deadline: DateTime.utc(2026, 12, 28, 21),
        priority: AcademicTaskPriority.high,
        estimatedMinutes: 60,
        remainingMinutes: remainingMinutes,
        status: AcademicTaskStatus.pending,
        source: AcademicTaskSource.manual,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    );
    return (
      uid: user.uid,
      logs: FirebaseStudyLogRepository(db, clock, uid: user.uid),
      tasks: tasks,
    );
  }

  StudyLog log({
    String id = 'manual-1',
    String? sessionId,
    String courseId = 'course-1',
    int minutes = 25,
    StudyLogMethod method = StudyLogMethod.manual,
  }) {
    final stamp = DateTime.now().toUtc();
    return StudyLog(
      id: sessionId == null ? id : StudyLog.idForSession(sessionId),
      taskId: 'task-1',
      courseId: courseId,
      sessionId: sessionId,
      studiedAt: method == StudyLogMethod.timer
          ? stamp
          : stamp.subtract(const Duration(minutes: 30)),
      actualMinutes: minutes,
      method: method,
      createdAt: stamp,
    );
  }

  // Historical sessions cannot be created through normal client rules.
  // Seed them only for the negative repository eligibility check below.
  Future<void> addSession(String uid, {required String status}) =>
      setFixture(userDoc(uid).collection('studySessions').doc('session-1'), {
        'taskId': 'task-1',
        'courseId': 'course-1',
        'startAt': Timestamp.fromDate(now.subtract(const Duration(hours: 1))),
        'endAt': Timestamp.fromDate(now),
        'plannedMinutes': 60,
        'status': status,
        'isPinned': false,
        'planRevision': 0,
        'createdAt': Timestamp.fromDate(createdAt),
        'updatedAt': Timestamp.fromDate(createdAt),
      });

  test('repeated save creates one log and one decrement', () async {
    final s = await student();
    final before = await inputRevision(s.uid);

    expect(
      await s.logs.recordStudySession(log()),
      StudyLogWriteResult.recorded,
    );
    expect(
      await s.logs.recordStudySession(log()),
      StudyLogWriteResult.alreadyRecorded,
    );

    expect(await logCount(s.uid), 1);
    expect((await taskData(s.uid, 'task-1'))['remainingMinutes'], 35);
    expect(await inputRevision(s.uid), before + 1);
    final stored = await s.logs.watchLogs().first;
    expect(stored.single.actualMinutes, 25);
    expect(stored.single.method, StudyLogMethod.manual);
  });

  test('concurrent saves of the same log ID write it once', () async {
    final s = await student();
    final before = await inputRevision(s.uid);
    // Three repositories, as if three taps or devices raced; Firestore
    // retries the losing transactions, which then see the stored log.
    final racers = [
      for (var i = 0; i < 3; i++)
        FirebaseStudyLogRepository(db, clock, uid: s.uid),
    ];

    final results = await Future.wait([
      for (final repository in racers) repository.recordStudySession(log()),
    ]);

    expect(
      results.where((r) => r == StudyLogWriteResult.recorded),
      hasLength(1),
    );
    expect(
      results.where((r) => r == StudyLogWriteResult.alreadyRecorded),
      hasLength(2),
    );
    expect(await logCount(s.uid), 1);
    expect((await taskData(s.uid, 'task-1'))['remainingMinutes'], 35);
    expect(await inputRevision(s.uid), before + 1);
  });

  test('concurrent different logs on one task both count', () async {
    final s = await student();
    final before = await inputRevision(s.uid);
    final other = FirebaseStudyLogRepository(db, clock, uid: s.uid);

    await Future.wait([
      s.logs.recordStudySession(log(id: 'race-a', minutes: 20)),
      other.recordStudySession(log(id: 'race-b', minutes: 15)),
    ]);

    expect(await logCount(s.uid), 2);
    // No lost update: 60 − 20 − 15, whichever transaction retried.
    expect((await taskData(s.uid, 'task-1'))['remainingMinutes'], 25);
    expect(await inputRevision(s.uid), before + 2);
  });

  test('concurrent duplicates on a completed task keep it completed', () async {
    final s = await student();
    await s.tasks.complete('task-1');
    final completed = await taskData(s.uid, 'task-1');
    final before = await inputRevision(s.uid);
    final other = FirebaseStudyLogRepository(db, clock, uid: s.uid);

    await Future.wait([
      s.logs.recordStudySession(log(id: 'late-log')),
      other.recordStudySession(log(id: 'late-log')),
    ]);

    final task = await taskData(s.uid, 'task-1');
    expect(task['status'], AcademicTaskStatus.completed.name);
    expect(task['completedAt'], completed['completedAt']);
    expect(task['remainingMinutes'], 0);
    expect(await logCount(s.uid), 1);
    expect(await inputRevision(s.uid), before + 1);
  });

  test('a planned session is completed; the task is not', () async {
    final s = await student();
    await setFixture(
      userDoc(s.uid).collection('studySessions').doc('session-1'),
      {
        'taskId': 'task-1',
        'courseId': 'course-1',
        'startAt': Timestamp.fromDate(now.subtract(const Duration(hours: 1))),
        'endAt': Timestamp.fromDate(now),
        'plannedMinutes': 60,
        'status': 'planned',
        'isPinned': false,
        'planRevision': 0,
        'createdAt': Timestamp.fromDate(createdAt),
        'updatedAt': Timestamp.fromDate(createdAt),
      },
    );
    final before = await inputRevision(s.uid);

    final timerLog = log(
      sessionId: 'session-1',
      minutes: 60,
      method: StudyLogMethod.timer,
    );
    await s.logs.recordStudySession(timerLog);
    await s.logs.recordStudySession(timerLog);

    final session = await userDoc(s.uid)
        .collection('studySessions')
        .doc('session-1')
        .get();
    expect(session.data()!['status'], 'completed');
    final task = await taskData(s.uid, 'task-1');
    expect(task['remainingMinutes'], 0);
    expect(task['status'], AcademicTaskStatus.pending.name);
    expect(task['completedAt'], isNull);
    expect(await logCount(s.uid), 1);
    expect(
      (await userDoc(s.uid).collection('studyLogs').get()).docs.single.id,
      'session_session-1',
    );
    expect(await inputRevision(s.uid), before + 1);
  });

  test('SFP-38 a session is logged after its task changed course', () async {
    final s = await student();
    await FirebaseCourseRepository(db, clock, uid: s.uid).add(
      Course(
        id: 'course-2',
        name: 'Operating Systems',
        difficulty: CourseDifficulty.medium,
        color: '#635BDB',
        isArchived: false,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    );
    final session = userDoc(s.uid).collection('studySessions').doc('session-1');
    await setFixture(session, {
      'taskId': 'task-1',
      'courseId': 'course-1',
      'startAt': Timestamp.fromDate(now.subtract(const Duration(hours: 1))),
      'endAt': Timestamp.fromDate(now),
      'plannedMinutes': 60,
      'status': 'planned',
      'isPinned': false,
      'planRevision': 0,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(createdAt),
    });
    final task = (await s.tasks.watchTasks().first).single;
    await s.tasks.update(task.copyWith(courseId: 'course-2'));

    // S18 sends the task's current course.
    expect(
      await s.logs.recordStudySession(
        log(sessionId: 'session-1', courseId: 'course-2'),
      ),
      StudyLogWriteResult.recorded,
    );
    final stored = (await session.get()).data()!;
    expect(stored['status'], 'completed');
    expect(stored['courseId'], 'course-1', reason: 'history is kept');
    expect((await taskData(s.uid, 'task-1'))['remainingMinutes'], 35);
  });

  test('remaining never goes negative', () async {
    final s = await student(remainingMinutes: 20);

    await s.logs.recordStudySession(log(minutes: 90));

    expect((await taskData(s.uid, 'task-1'))['remainingMinutes'], 0);
  });

  test('a log on a completed task keeps it completed', () async {
    final s = await student();
    await s.tasks.complete('task-1');
    final completedAt = (await taskData(s.uid, 'task-1'))['completedAt'];

    await s.logs.recordStudySession(log());

    final task = await taskData(s.uid, 'task-1');
    expect(task['status'], AcademicTaskStatus.completed.name);
    expect(task['remainingMinutes'], 0);
    expect(task['completedAt'], completedAt);
    expect(await logCount(s.uid), 1);
  });

  test('a failed transaction is surfaced and writes nothing', () async {
    final s = await student();
    final before = await inputRevision(s.uid);

    await expectLater(
      s.logs.recordStudySession(log(courseId: 'other-course')),
      throwsA(
        isA<StudyLogRepositoryFailure>().having(
          (f) => f.code,
          'code',
          StudyLogRepositoryError.mismatchedLog,
        ),
      ),
    );
    await expectLater(
      s.logs.recordStudySession(log(sessionId: 'missing-session')),
      throwsA(
        isA<StudyLogRepositoryFailure>().having(
          (f) => f.code,
          'code',
          StudyLogRepositoryError.sessionNotFound,
        ),
      ),
    );
    expect(await logCount(s.uid), 0);
    expect((await taskData(s.uid, 'task-1'))['remainingMinutes'], 60);
    expect(await inputRevision(s.uid), before);

    await s.tasks.delete('task-1');
    final afterDelete = await inputRevision(s.uid);
    await expectLater(
      s.logs.recordStudySession(log(id: 'manual-2')),
      throwsA(
        isA<StudyLogRepositoryFailure>().having(
          (f) => f.code,
          'code',
          StudyLogRepositoryError.deletedTask,
        ),
      ),
    );

    expect(await logCount(s.uid), 0);
    expect(await inputRevision(s.uid), afterDelete);
  });

  test('watchLogs filters by time range and task', () async {
    final s = await student();
    final recorded = log(id: 'a', minutes: 10);
    await s.logs.recordStudySession(recorded);

    final inRange = await s.logs
        .watchLogs(
          from: recorded.createdAt.subtract(const Duration(hours: 1)),
          until: recorded.createdAt,
          taskId: 'task-1',
        )
        .first;
    final otherTask = await s.logs.watchLogs(taskId: 'task-2').first;
    final tooLate = await s.logs.watchLogs(from: recorded.createdAt).first;

    expect(inRange.single.id, 'a');
    expect(
      StudyLog.fromMap(
        id: 'a',
        map: (await userDoc(
          s.uid,
        ).collection('studyLogs').doc('a').get()).data()!,
        dateCodec: firestoreDateCodec,
      ),
      inRange.single,
    );
    expect(otherTask, isEmpty);
    expect(tooLate, isEmpty);
  });

  test(
    'SFP-59: the commit sets plannerState.lastStudyLogId to the log',
    () async {
      final s = await student();
      final before = await inputRevision(s.uid);

      await s.logs.recordStudySession(log(id: 'marker-log'));

      final state = await userDoc(s.uid)
          .collection('plannerState')
          .doc('current')
          .get();
      expect(state.data()!['lastStudyLogId'], 'marker-log');
      expect(await inputRevision(s.uid), before + 1);
    },
  );

  test('SFP-59: a completed or cancelled session is refused', () async {
    for (final status in ['completed', 'cancelled']) {
      final s = await student();
      await addSession(s.uid, status: status);
      final before = await inputRevision(s.uid);

      await expectLater(
        s.logs.recordStudySession(log(sessionId: 'session-1')),
        throwsA(
          isA<StudyLogRepositoryFailure>().having(
            (f) => f.code,
            'code',
            StudyLogRepositoryError.sessionNotPlanned,
          ),
        ),
      );
      expect(await logCount(s.uid), 0);
      expect((await taskData(s.uid, 'task-1'))['remainingMinutes'], 60);
      expect(await inputRevision(s.uid), before);
      await authRepository.logout();
    }
  });

  test(
    'SFP-59: minutes outside 1–600 manual / 1–1440 timer are refused',
    () async {
      final s = await student();

      for (final tooLong in [
        log(id: 'manual-601', minutes: 601),
        log(id: 'timer-1441', minutes: 1441, method: StudyLogMethod.timer),
      ]) {
        await expectLater(
          s.logs.recordStudySession(tooLong),
          throwsA(
            isA<StudyLogRepositoryFailure>().having(
              (f) => f.code,
              'code',
              StudyLogRepositoryError.minutesOutOfRange,
            ),
          ),
        );
      }
      expect(await logCount(s.uid), 0);
    },
  );
}
