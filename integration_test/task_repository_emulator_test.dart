// SFP-16 (SF-012): FirebaseTaskRepository against the local Firebase
// Emulator Suite. Synthetic accounts only; never runs against the cloud.
//
// Run with Auth + Firestore emulators and an Android emulator connected:
//   flutter test integration_test/task_repository_emulator_test.dart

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
import 'package:studyflow/features/tasks/data/firebase_task_repository.dart';
import 'package:studyflow/features/tasks/data/task_repository_failure.dart';
import 'package:studyflow/models/models.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseFirestore db;
  late FirebaseAuthRepository authRepository;
  final run = DateTime.now().microsecondsSinceEpoch;
  var sequence = 0;
  String email() => 'sfp16-$run-${sequence++}@example.test';
  const password = 'Password1';
  final createdAt = DateTime.utc(2026, 12, 12, 8);
  final mutationTime = DateTime.utc(2026, 12, 12, 12);
  final deadline = DateTime.utc(2026, 12, 15, 10, 30);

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

  Course course({String id = 'course-1', bool archived = false}) => Course(
    id: id,
    name: 'Databases',
    difficulty: CourseDifficulty.medium,
    color: '#635BDB',
    isArchived: archived,
    createdAt: createdAt,
    updatedAt: archived ? mutationTime : createdAt,
    archivedAt: archived ? mutationTime : null,
  );

  AcademicTask task({
    String id = 'task-1',
    String courseId = 'course-1',
    String title = 'Database assignment',
    DateTime? taskDeadline,
    int estimatedMinutes = 180,
    int remainingMinutes = 180,
    AcademicTaskStatus status = AcademicTaskStatus.pending,
    DateTime? completedAt,
    DateTime? updatedAt,
  }) => AcademicTask(
    id: id,
    courseId: courseId,
    title: title,
    type: AcademicTaskType.assignment,
    deadline: taskDeadline ?? deadline,
    priority: AcademicTaskPriority.high,
    estimatedMinutes: estimatedMinutes,
    remainingMinutes: remainingMinutes,
    status: status,
    source: AcademicTaskSource.manual,
    createdAt: createdAt,
    updatedAt: updatedAt ?? createdAt,
    completedAt: completedAt,
  );

  test(
    'transactional CRUD preserves history and increments revision',
    () async {
      final user = await authRepository.register(
        fullName: 'Task Owner',
        email: email(),
        password: password,
      );
      final courses = FirebaseCourseRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      final tasks = FirebaseTaskRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      await courses.add(course());

      final original = task();
      await tasks.add(original);
      expect(await inputRevision(db, user.uid), 1);
      expect(
        (await tasks.watchTasks().firstWhere((items) => items.isNotEmpty))
            .single,
        original,
      );

      final edited = original.copyWith(
        title: 'Updated database assignment',
        priority: AcademicTaskPriority.medium,
        updatedAt: createdAt.add(const Duration(hours: 1)),
      );
      await tasks.update(edited);
      expect(await inputRevision(db, user.uid), 2);
      expect(
        (await tasks.watchTasks().firstWhere(
          (items) => items.singleOrNull?.title == edited.title,
        )).single.priority,
        AcademicTaskPriority.medium,
      );

      await tasks.complete(original.id);
      expect(await inputRevision(db, user.uid), 3);
      final completed = (await tasks.watchTasks().firstWhere(
        (items) => items.singleOrNull?.status == AcademicTaskStatus.completed,
      )).single;
      expect(completed.completedAt, mutationTime);
      expect(completed.remainingMinutes, 0);

      await tasks.complete(original.id);
      expect(await inputRevision(db, user.uid), 3);

      await tasks.delete(original.id);
      expect(await inputRevision(db, user.uid), 4);
      expect(
        await tasks.watchTasks().firstWhere((items) => items.isEmpty),
        isEmpty,
      );
      final historical =
          (await tasks
                  .watchTasks(includeDeleted: true)
                  .firstWhere((items) => items.singleOrNull?.deletedAt != null))
              .single;
      expect(historical.id, original.id);
      expect(historical.createdAt, createdAt);
      expect(historical.completedAt, mutationTime);
      expect(historical.deletedAt, mutationTime);

      await tasks.delete(original.id);
      expect(await inputRevision(db, user.uid), 4);
    },
  );

  test(
    'inactive course rejects add without a task or revision write',
    () async {
      final user = await authRepository.register(
        fullName: 'Archived Course Owner',
        email: email(),
        password: password,
      );
      final courses = FirebaseCourseRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      final tasks = FirebaseTaskRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      await courses.add(course());
      await courses.archive('course-1');
      expect(await inputRevision(db, user.uid), 1);

      await expectLater(
        tasks.add(task()),
        throwsA(
          isA<TaskRepositoryFailure>().having(
            (error) => error.code,
            'code',
            TaskRepositoryError.inactiveCourse,
          ),
        ),
      );
      expect(await inputRevision(db, user.uid), 1);
      expect(
        (await db.collection('users').doc(user.uid).collection('tasks').get())
            .docs,
        isEmpty,
      );
    },
  );

  test(
    'duplicate IDs and missing planner state do not partially write',
    () async {
      final user = await authRepository.register(
        fullName: 'Atomic Task Owner',
        email: email(),
        password: password,
      );
      final courses = FirebaseCourseRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      final tasks = FirebaseTaskRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      await courses.add(course());
      await tasks.add(task());

      await expectLater(
        tasks.add(task()),
        throwsA(
          isA<TaskRepositoryFailure>().having(
            (error) => error.code,
            'code',
            TaskRepositoryError.alreadyExists,
          ),
        ),
      );
      expect(await inputRevision(db, user.uid), 1);

      await db
          .collection('users')
          .doc(user.uid)
          .collection('plannerState')
          .doc('current')
          .delete();
      await expectLater(
        tasks.add(task(id: 'task-2')),
        throwsA(
          isA<TaskRepositoryFailure>().having(
            (error) => error.code,
            'code',
            TaskRepositoryError.accountSetupIncomplete,
          ),
        ),
      );
      final storedTasks = await db
          .collection('users')
          .doc(user.uid)
          .collection('tasks')
          .get();
      expect(storedTasks.docs.map((doc) => doc.id), ['task-1']);
    },
  );

  test(
    'estimate edits preserve latest progress and ignore stale remaining',
    () async {
      final user = await authRepository.register(
        fullName: 'Estimate Owner',
        email: email(),
        password: password,
      );
      final courses = FirebaseCourseRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      final tasks = FirebaseTaskRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      await courses.add(course());
      final staleForm = task();
      await tasks.add(staleForm);
      await recordStudy(
        db,
        user.uid,
        staleForm,
        logId: 'progress-60',
        actualMinutes: 60,
        at: mutationTime,
      );
      expect(await inputRevision(db, user.uid), 2);

      await tasks.update(
        staleForm.copyWith(
          title: 'Edited from a stale form',
          remainingMinutes: 180,
        ),
      );
      var stored = await readTask(db, user.uid, staleForm.id);
      expect(stored.remainingMinutes, 120);
      expect(stored.updatedAt, mutationTime);
      expect(await inputRevision(db, user.uid), 3);

      await tasks.update(
        stored.copyWith(estimatedMinutes: 300, remainingMinutes: 999),
      );
      stored = await readTask(db, user.uid, staleForm.id);
      expect(stored.estimatedMinutes, 300);
      expect(stored.remainingMinutes, 240);
      expect(await inputRevision(db, user.uid), 4);

      await tasks.update(
        stored.copyWith(estimatedMinutes: 150, remainingMinutes: 1),
      );
      stored = await readTask(db, user.uid, staleForm.id);
      expect(stored.estimatedMinutes, 150);
      expect(stored.remainingMinutes, 90);
      expect(await inputRevision(db, user.uid), 5);

      final log = await db
          .collection('users')
          .doc(user.uid)
          .collection('studyLogs')
          .doc('progress-60')
          .get();
      expect(log.exists, isTrue);
      expect(log.data()!['actualMinutes'], 60);
    },
  );

  test(
    'estimate clamp limitation is explicit and never auto-completes',
    () async {
      final user = await authRepository.register(
        fullName: 'Estimate Clamp Owner',
        email: email(),
        password: password,
      );
      final courses = FirebaseCourseRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      final tasks = FirebaseTaskRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      await courses.add(course());
      final original = task();
      await tasks.add(original);
      await recordStudy(
        db,
        user.uid,
        original,
        logId: 'progress-120',
        actualMinutes: 120,
        at: mutationTime,
      );

      await tasks.update(
        original.copyWith(estimatedMinutes: 100, remainingMinutes: 180),
      );
      var stored = await readTask(db, user.uid, original.id);
      expect(stored.remainingMinutes, 0);
      expect(stored.status, AcademicTaskStatus.pending);

      await tasks.update(
        stored.copyWith(estimatedMinutes: 200, remainingMinutes: 0),
      );
      stored = await readTask(db, user.uid, original.id);
      expect(stored.remainingMinutes, 100, reason: 'documented D-036 clamp');
      expect(stored.status, AcademicTaskStatus.pending);
      expect(await inputRevision(db, user.uid), 4);

      final log = await db
          .collection('users')
          .doc(user.uid)
          .collection('studyLogs')
          .doc('progress-120')
          .get();
      expect(log.data()!['actualMinutes'], 120);
    },
  );

  test('stale edit cannot reopen or directly complete a task', () async {
    final user = await authRepository.register(
      fullName: 'Completion Owner',
      email: email(),
      password: password,
    );
    final courses = FirebaseCourseRepository(
      db,
      FixedClock(mutationTime),
      uid: user.uid,
    );
    final tasks = FirebaseTaskRepository(
      db,
      FixedClock(mutationTime),
      uid: user.uid,
    );
    await courses.add(course());
    final staleForm = task();
    await tasks.add(staleForm);
    await tasks.complete(staleForm.id);

    await tasks.update(staleForm.copyWith(title: 'Stale title edit'));
    final completed = await readTask(db, user.uid, staleForm.id);
    expect(completed.status, AcademicTaskStatus.completed);
    expect(completed.completedAt, mutationTime);
    expect(completed.remainingMinutes, 0);
    expect(await inputRevision(db, user.uid), 3);

    await tasks.update(
      staleForm.copyWith(
        title: 'Completed metadata edit',
        estimatedMinutes: 300,
        remainingMinutes: 999,
        status: AcademicTaskStatus.pending,
        completedAt: null,
      ),
    );
    final editedCompleted = await readTask(db, user.uid, staleForm.id);
    expect(editedCompleted.title, 'Completed metadata edit');
    expect(editedCompleted.estimatedMinutes, 300);
    expect(editedCompleted.remainingMinutes, 0);
    expect(editedCompleted.status, AcademicTaskStatus.completed);
    expect(editedCompleted.completedAt, mutationTime);
    expect(await inputRevision(db, user.uid), 4);

    final active = task(id: 'task-2');
    await tasks.add(active);
    await expectLater(
      tasks.update(
        active.copyWith(
          status: AcademicTaskStatus.completed,
          completedAt: mutationTime,
        ),
      ),
      throwsA(
        isA<TaskRepositoryFailure>().having(
          (error) => error.code,
          'code',
          TaskRepositoryError.invalidData,
        ),
      ),
    );
    expect(
      (await readTask(db, user.uid, active.id)).status,
      AcademicTaskStatus.pending,
    );
    expect(await inputRevision(db, user.uid), 5);
  });

  test(
    'archived-course task must move to active course but can complete/delete',
    () async {
      final user = await authRepository.register(
        fullName: 'Course Lifecycle Owner',
        email: email(),
        password: password,
      );
      final courses = FirebaseCourseRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      final tasks = FirebaseTaskRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      await courses.add(course());
      await courses.add(course(id: 'course-2'));
      await tasks.add(task(id: 'move-task'));
      await tasks.add(task(id: 'complete-task'));
      await tasks.add(task(id: 'delete-task'));
      await courses.archive('course-1');
      expect(await inputRevision(db, user.uid), 4);

      final moveTask = await readTask(db, user.uid, 'move-task');
      await expectLater(
        tasks.update(moveTask.copyWith(title: 'Blocked edit')),
        throwsA(
          isA<TaskRepositoryFailure>().having(
            (error) => error.code,
            'code',
            TaskRepositoryError.inactiveCourse,
          ),
        ),
      );
      expect(await inputRevision(db, user.uid), 4);

      await tasks.update(moveTask.copyWith(courseId: 'course-2'));
      expect((await readTask(db, user.uid, 'move-task')).courseId, 'course-2');
      expect(await inputRevision(db, user.uid), 5);

      await tasks.complete('complete-task');
      await tasks.delete('delete-task');
      expect(
        (await readTask(db, user.uid, 'complete-task')).status,
        AcademicTaskStatus.completed,
      );
      expect((await readTask(db, user.uid, 'delete-task')).isDeleted, isTrue);
      expect(await inputRevision(db, user.uid), 7);
    },
  );

  test('repository failure paths leave stored tasks unchanged', () async {
    final user = await authRepository.register(
      fullName: 'Failure Owner',
      email: email(),
      password: password,
    );
    final courses = FirebaseCourseRepository(
      db,
      FixedClock(mutationTime),
      uid: user.uid,
    );
    final tasks = FirebaseTaskRepository(
      db,
      FixedClock(mutationTime),
      uid: user.uid,
    );
    await courses.add(course());
    await tasks.add(task(id: 'deleted-task'));
    await tasks.delete('deleted-task');

    await expectLater(
      tasks.update(task(id: 'deleted-task', title: 'Illegal edit')),
      throwsA(isTaskFailure(TaskRepositoryError.deletedTask)),
    );
    await expectLater(
      tasks.complete('deleted-task'),
      throwsA(isTaskFailure(TaskRepositoryError.deletedTask)),
    );
    for (final action in <Future<void> Function()>[
      () => tasks.update(task(id: 'missing-task')),
      () => tasks.complete('missing-task'),
      () => tasks.delete('missing-task'),
    ]) {
      await expectLater(
        action(),
        throwsA(isTaskFailure(TaskRepositoryError.notFound)),
      );
    }

    await tasks.add(task(id: 'atomic-task'));
    final before = await readTask(db, user.uid, 'atomic-task');
    await db
        .collection('users')
        .doc(user.uid)
        .collection('plannerState')
        .doc('current')
        .delete();
    for (final action in <Future<void> Function()>[
      () => tasks.update(before.copyWith(title: 'Must not persist')),
      () => tasks.complete(before.id),
      () => tasks.delete(before.id),
    ]) {
      await expectLater(
        action(),
        throwsA(isTaskFailure(TaskRepositoryError.accountSetupIncomplete)),
      );
      expect(await readTask(db, user.uid, before.id), before);
    }
  });

  test(
    'deadline microseconds round-trip with the exact overdue boundary',
    () async {
      final user = await authRepository.register(
        fullName: 'Deadline Owner',
        email: email(),
        password: password,
      );
      final courses = FirebaseCourseRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      final tasks = FirebaseTaskRepository(
        db,
        FixedClock(mutationTime),
        uid: user.uid,
      );
      await courses.add(course());
      final exactDeadline = DateTime.utc(2026, 12, 15, 10, 30, 0, 123, 456);
      await tasks.add(task(taskDeadline: exactDeadline));

      final stored = await readTask(db, user.uid, 'task-1');
      expect(stored.deadline, exactDeadline);
      expect(stored.isOverdueAt(exactDeadline), isFalse);
      expect(
        stored.isOverdueAt(exactDeadline.add(const Duration(microseconds: 1))),
        isTrue,
      );
    },
  );

  test('task streams and writes stay isolated by owner path', () async {
    final userA = await authRepository.register(
      fullName: 'Task Owner A',
      email: email(),
      password: password,
    );
    final coursesA = FirebaseCourseRepository(
      db,
      FixedClock(mutationTime),
      uid: userA.uid,
    );
    final tasksA = FirebaseTaskRepository(
      db,
      FixedClock(mutationTime),
      uid: userA.uid,
    );
    await coursesA.add(course());
    await tasksA.add(task());
    await authRepository.logout();

    final userB = await authRepository.register(
      fullName: 'Task Owner B',
      email: email(),
      password: password,
    );
    final tasksB = FirebaseTaskRepository(
      db,
      FixedClock(mutationTime),
      uid: userB.uid,
    );
    expect(await tasksB.watchTasks().first, isEmpty);
    await expectLater(
      db
          .collection('users')
          .doc(userA.uid)
          .collection('tasks')
          .doc('task-1')
          .get(const GetOptions(source: Source.server)),
      throwsA(
        isA<FirebaseException>().having(
          (error) => error.code,
          'code',
          'permission-denied',
        ),
      ),
    );
  });
}

Matcher isTaskFailure(TaskRepositoryError code) =>
    isA<TaskRepositoryFailure>().having((error) => error.code, 'code', code);

Future<AcademicTask> readTask(
  FirebaseFirestore db,
  String uid,
  String taskId,
) async {
  final snapshot = await db
      .collection('users')
      .doc(uid)
      .collection('tasks')
      .doc(taskId)
      .get();
  return AcademicTask.fromMap(
    id: snapshot.id,
    map: snapshot.data()!,
    dateCodec: firestoreDateCodec,
  );
}

Future<void> recordStudy(
  FirebaseFirestore db,
  String uid,
  AcademicTask staleTask, {
  required String logId,
  required int actualMinutes,
  required DateTime at,
}) async {
  final userRef = db.collection('users').doc(uid);
  final taskRef = userRef.collection('tasks').doc(staleTask.id);
  final logRef = userRef.collection('studyLogs').doc(logId);
  final plannerRef = userRef.collection('plannerState').doc('current');
  // The log carries the real time and the commit sets lastStudyLogId, as the
  // rules require (SFP-59, D-053); the task keeps the test's clock.
  final loggedAt = DateTime.now().toUtc();
  final log = StudyLog(
    id: logId,
    taskId: staleTask.id,
    courseId: staleTask.courseId,
    studiedAt: loggedAt,
    actualMinutes: actualMinutes,
    method: StudyLogMethod.manual,
    createdAt: loggedAt,
  );
  await db.runTransaction((transaction) async {
    final currentSnapshot = await transaction.get(taskRef);
    final plannerSnapshot = await transaction.get(plannerRef);
    final current = AcademicTask.fromMap(
      id: currentSnapshot.id,
      map: currentSnapshot.data()!,
      dateCodec: firestoreDateCodec,
    );
    expect(plannerSnapshot.exists, isTrue);
    transaction.set(logRef, log.toMap(dateCodec: firestoreDateCodec));
    transaction.update(taskRef, {
      'remainingMinutes': (current.remainingMinutes - actualMinutes).clamp(
        0,
        1 << 31,
      ),
      'updatedAt': Timestamp.fromDate(at),
    });
    transaction.update(plannerRef, {
      'inputRevision': FieldValue.increment(1),
      'lastStudyLogId': logId,
    });
  });
}

Future<int> inputRevision(FirebaseFirestore db, String uid) async {
  final snapshot = await db
      .collection('users')
      .doc(uid)
      .collection('plannerState')
      .doc('current')
      .get();
  return snapshot.data()!['inputRevision'] as int;
}
