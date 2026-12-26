// SFP-46: cancelling a repository stream must cancel its Firestore listener at
// once. Otherwise the listener outlives sign-out, the rules reject it, and the
// error has no handler left.

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firestore_date_codec.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/data/firebase_availability_repository.dart';
import 'package:studyflow/features/calendar/data/firebase_class_repository.dart';
import 'package:studyflow/features/courses/data/course_repository_failure.dart';
import 'package:studyflow/features/courses/data/firebase_course_repository.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/planner/data/firebase_planner_repository.dart';
import 'package:studyflow/features/profile/data/firebase_student_repository.dart';
import 'package:studyflow/features/settings/data/firebase_settings_repository.dart';
import 'package:studyflow/features/study_tracking/data/in_memory_study_log_repository.dart';
import 'package:studyflow/features/tasks/data/firebase_task_repository.dart';
import 'package:studyflow/features/tasks/data/task_repository_failure.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../../auth/fake_auth_repository.dart';
import '../../models/model_fixtures.dart';
import 'fake_firestore.dart';

const _uid = 'uid-a';
const _clock = SystemClock();
final _denied = FirebaseException(
  plugin: 'cloud_firestore',
  code: 'permission-denied',
);

Json _course(String id, {String? name}) =>
    buildCourse(id: id, name: name ?? id).toMap(dateCodec: firestoreDateCodec);

Json _task(String id, {DateTime? deadline}) => buildAcademicTask(
  id: id,
  taskDeadline: deadline,
).toMap(dateCodec: firestoreDateCodec);

/// Every repository watch method that listens to Firestore.
final _watchMethods = <String, Stream<Object?> Function(FakeFirestore)>{
  'courses': (db) =>
      FirebaseCourseRepository(db, _clock, uid: _uid).watchCourses(),
  'courses with archived': (db) => FirebaseCourseRepository(
    db,
    _clock,
    uid: _uid,
  ).watchCourses(includeArchived: true),
  'tasks': (db) => FirebaseTaskRepository(db, _clock, uid: _uid).watchTasks(),
  'tasks with deleted': (db) => FirebaseTaskRepository(
    db,
    _clock,
    uid: _uid,
  ).watchTasks(includeDeleted: true),
  'profile': (db) =>
      FirebaseStudentRepository(firestore: db, uid: _uid).watchProfile(),
  'classes': (db) =>
      FirebaseClassRepository(firestore: db, uid: _uid).watchClasses(),
  'weekly availability': (db) => FirebaseAvailabilityRepository(
    firestore: db,
    uid: _uid,
  ).watchAvailability(),
  'date overrides': (db) =>
      FirebaseAvailabilityRepository(firestore: db, uid: _uid).watchOverrides(
        from: LocalDate(2026, 12, 21),
        until: LocalDate(2026, 12, 28),
      ),
  'planner sessions': (db) =>
      FirebasePlannerRepository(firestore: db, uid: _uid).watchSessions(
        from: DateTime.utc(2026, 12, 21),
        to: DateTime.utc(2026, 12, 28),
      ),
  'planner state': (db) =>
      FirebasePlannerRepository(firestore: db, uid: _uid).watchPlannerState(),
  'settings': (db) =>
      FirebaseSettingsRepository(firestore: db, uid: _uid).watchSettings(),
};

/// Runs [body] in its own zone and returns the errors nobody handled.
Future<List<Object>> _uncaughtErrorsOf(Future<void> Function() body) async {
  final uncaught = <Object>[];
  // A failed expect in [body] cannot cross the error zone by itself: without
  // this the test would hang until its timeout.
  AsyncError? failure;
  await runZonedGuarded(() async {
    try {
      await body();
    } on Object catch (error, stackTrace) {
      failure = AsyncError(error, stackTrace);
    }
  }, (error, _) => uncaught.add(error));
  if (failure case final AsyncError failed) {
    Error.throwWithStackTrace(failed.error, failed.stackTrace);
  }
  return uncaught;
}

void main() {
  for (final MapEntry(key: name, value: watch) in _watchMethods.entries) {
    group('$name stream', () {
      late FakeFirestore db;
      setUp(() => db = FakeFirestore());

      test(
        'cancel ends the Firestore listener without another event',
        () async {
          final subscription = watch(db).listen((_) {});
          await pumpEventQueue();
          expect(db.listens.single.isActive, isTrue);

          // An async* wrapper only completes this at its next source event.
          await subscription.cancel().timeout(const Duration(seconds: 2));

          expect(db.listens.single.isActive, isFalse);
        },
      );

      test('an error after cancel is neither delivered nor uncaught', () async {
        final received = <Object?>[];
        final uncaught = await _uncaughtErrorsOf(() async {
          final subscription = watch(db)
              .listen(received.add, onError: received.add);
          await pumpEventQueue();
          // Riverpod does not await cancel() either.
          unawaited(subscription.cancel());
          await pumpEventQueue();
          db.listens.single.emitError(_denied);
          await pumpEventQueue();
        });

        expect(uncaught, isEmpty);
        expect(received, isEmpty);
      });
    });
  }

  test('auth state stream: cancel ends the Firebase Auth listener', () async {
    final auth = _FakeFirebaseAuth();
    final subscription = FirebaseAuthRepository(
      auth: auth,
      firestore: FakeFirestore(),
    ).watchAuthState().listen((_) {});
    expect(auth.states.hasListener, isTrue);

    await subscription.cancel().timeout(const Duration(seconds: 2));

    expect(auth.states.hasListener, isFalse);
  });

  test('study log stream: a cancelled consumer gets no later logs', () async {
    final repository = InMemoryStudyLogRepository();
    addTearDown(repository.close);
    final received = <List<StudyLog>>[];
    final subscription = repository.watchLogs().listen(received.add);
    await pumpEventQueue();
    expect(received, [isEmpty]);

    await subscription.cancel().timeout(const Duration(seconds: 2));
    await repository.recordStudySession(
      StudyLog(
        id: 'log-1',
        taskId: 'task-1',
        courseId: 'course-1',
        actualMinutes: 25,
        method: StudyLogMethod.manual,
        studiedAt: createdAt,
        createdAt: createdAt,
      ),
    );
    await pumpEventQueue();

    expect(received, hasLength(1));
  });

  group('watchCourses while subscribed', () {
    late FakeFirestore db;
    late FirebaseCourseRepository repository;
    setUp(() {
      db = FakeFirestore();
      repository = FirebaseCourseRepository(db, _clock, uid: _uid);
    });

    test('keeps the owner path, filters and ordering', () async {
      repository.watchCourses().listen((_) {});
      repository.watchCourses(includeArchived: true).listen((_) {});
      await pumpEventQueue();

      expect(db.listens.map((l) => l.path).toSet(), {'users/$_uid/courses'});
      expect(db.listens[0].constraints, [
        'isArchived == false',
        'order by name',
      ]);
      expect(db.listens[1].constraints, ['order by name']);
    });

    test('delivers sorted, unmodifiable snapshots and later updates', () async {
      final received = <List<Course>>[];
      repository.watchCourses().listen(received.add);
      await pumpEventQueue();

      db.listens.single.emitDocs({
        'c2': _course('c2', name: 'Same'),
        'c1': _course('c1', name: 'Same'),
        'c0': _course('c0', name: 'Algorithms'),
      });
      await pumpEventQueue();
      db.listens.single.emitDocs({'c1': _course('c1', name: 'Same')});
      await pumpEventQueue();

      expect(
        [
          for (final courses in received) [for (final c in courses) c.id],
        ],
        [
          ['c0', 'c1', 'c2'],
          ['c1'],
        ],
      );
      expect(received.first.clear, throwsUnsupportedError);
    });

    test('maps Firebase errors to the typed failure, then ends', () async {
      final expectation = expectLater(
        repository.watchCourses(),
        emitsInOrder([
          emitsError(
            isA<CourseRepositoryFailure>().having(
              (e) => e.code,
              'code',
              CourseRepositoryError.permissionDenied,
            ),
          ),
          emitsDone,
        ]),
      );
      await pumpEventQueue();
      db.listens.single.emitError(_denied);
      await expectation;
      expect(db.listens.single.isActive, isFalse);
    });

    for (final MapEntry(key: reason, value: broken) in {
      'a wrong field type': {'name': 42},
      'an invalid value': {'name': ' '},
    }.entries) {
      test('$reason ends the stream with invalidData', () async {
        final expectation = expectLater(
          repository.watchCourses(),
          emitsInOrder([
            emitsError(
              isA<CourseRepositoryFailure>().having(
                (e) => e.code,
                'code',
                CourseRepositoryError.invalidData,
              ),
            ),
            emitsDone,
          ]),
        );
        await pumpEventQueue();
        db.listens.single.emitDocs({
          'c1': {..._course('c1'), ...broken},
        });
        await expectation;
        expect(db.listens.single.isActive, isFalse);
      });
    }

    test('cancelling one subscription leaves the others working', () async {
      final kept = <List<Course>>[];
      final cancelled = repository.watchCourses().listen((_) {});
      repository.watchCourses().listen(kept.add);
      await pumpEventQueue();
      unawaited(cancelled.cancel());
      await pumpEventQueue();
      final later = <List<Course>>[];
      repository.watchCourses().listen(later.add);
      await pumpEventQueue();

      for (final listen in db.listens) {
        listen.emitDocs({'c1': _course('c1')});
      }
      await pumpEventQueue();

      expect(kept.single.single.id, 'c1');
      expect(later.single.single.id, 'c1');
    });
  });

  group('watchTasks while subscribed', () {
    late FakeFirestore db;
    late FirebaseTaskRepository repository;
    setUp(() {
      db = FakeFirestore();
      repository = FirebaseTaskRepository(db, _clock, uid: _uid);
    });

    test('keeps the owner path, filters and ordering', () async {
      repository.watchTasks().listen((_) {});
      repository.watchTasks(includeDeleted: true).listen((_) {});
      await pumpEventQueue();

      expect(db.listens.map((l) => l.path).toSet(), {'users/$_uid/tasks'});
      expect(db.listens[0].constraints, [
        'deletedAt is null',
        'order by deadline',
      ]);
      expect(db.listens[1].constraints, ['order by deadline']);
    });

    test('delivers sorted, unmodifiable snapshots and later updates', () async {
      final received = <List<AcademicTask>>[];
      repository.watchTasks().listen(received.add);
      await pumpEventQueue();

      db.listens.single.emitDocs({
        't2': _task('t2'),
        't1': _task('t1'),
        't0': _task('t0', deadline: deadline.subtract(const Duration(days: 1))),
      });
      await pumpEventQueue();
      db.listens.single.emitDocs({'t1': _task('t1')});
      await pumpEventQueue();

      expect(
        [
          for (final tasks in received) [for (final t in tasks) t.id],
        ],
        [
          ['t0', 't1', 't2'],
          ['t1'],
        ],
      );
      expect(received.first.clear, throwsUnsupportedError);
    });

    test('maps Firebase errors to the typed failure, then ends', () async {
      final expectation = expectLater(
        repository.watchTasks(),
        emitsInOrder([
          emitsError(
            isA<TaskRepositoryFailure>().having(
              (e) => e.code,
              'code',
              TaskRepositoryError.permissionDenied,
            ),
          ),
          emitsDone,
        ]),
      );
      await pumpEventQueue();
      db.listens.single.emitError(_denied);
      await expectation;
      expect(db.listens.single.isActive, isFalse);
    });

    for (final MapEntry(key: reason, value: broken) in {
      'a wrong field type': {'title': 42},
      'an invalid value': {'title': ' '},
    }.entries) {
      test('$reason ends the stream with invalidData', () async {
        final expectation = expectLater(
          repository.watchTasks(),
          emitsInOrder([
            emitsError(
              isA<TaskRepositoryFailure>().having(
                (e) => e.code,
                'code',
                TaskRepositoryError.invalidData,
              ),
            ),
            emitsDone,
          ]),
        );
        await pumpEventQueue();
        db.listens.single.emitDocs({
          't1': {..._task('t1'), ...broken},
        });
        await expectation;
        expect(db.listens.single.isActive, isFalse);
      });
    }
  });

  test('switching accounts ends A\'s listeners and B sees only B', () async {
    final db = FakeFirestore();
    final auth = FakeAuthRepository()
      ..addAccount('a@example.test', 'Password1', uid: 'uid-a')
      ..addAccount('b@example.test', 'Password1', uid: 'uid-b');
    final courseNames = <String>[];
    final taskIds = <String>[];

    final uncaught = await _uncaughtErrorsOf(() async {
      final container = ProviderContainer(
        overrides: [
          firestoreProvider.overrideWithValue(db),
          authRepositoryProvider.overrideWithValue(auth),
        ],
      );
      addTearDown(container.dispose);

      await auth.login(email: 'a@example.test', password: 'Password1');
      // What the signed-in screens do; the auth gate removes them on sign-out.
      List<ProviderSubscription<Object?>> openScreens() => [
        container.listen<AsyncValue<List<Course>>>(coursesProvider, (_, next) {
          courseNames.addAll([...?next.value?.map((c) => c.name)]);
        }, fireImmediately: true),
        container.listen(taskCoursesProvider, (_, _) {}),
        container.listen<AsyncValue<List<AcademicTask>>>(tasksProvider, (
          _,
          next,
        ) {
          taskIds.addAll([...?next.value?.map((t) => t.id)]);
        }, fireImmediately: true),
      ];
      final screensOfA = openScreens();
      await pumpEventQueue();
      final listensOfA = [...db.listens];
      expect(db.on('users/uid-a/courses'), hasLength(2));
      expect(db.on('users/uid-a/tasks'), hasLength(1));
      db.on('users/uid-a/courses').first.emitDocs({'ca': _course('A course')});
      db.on('users/uid-a/tasks').first.emitDocs({'A task': _task('A task')});
      await pumpEventQueue();
      expect(courseNames.toSet(), {'A course'});
      expect(taskIds.toSet(), {'A task'});

      await auth.logout();
      await pumpEventQueue();
      expect([for (final l in listensOfA) l.isActive], everyElement(isFalse));

      for (final screen in screensOfA) {
        screen.close();
      }
      await pumpEventQueue();
      courseNames.clear();
      taskIds.clear();
      await auth.login(email: 'b@example.test', password: 'Password1');
      openScreens();
      await pumpEventQueue();
      // Late events of A's old listeners: one stale snapshot, one rejection.
      db.on('users/uid-a/tasks').first.emitDocs({'A task': _task('A task')});
      for (final listen in listensOfA) {
        listen.emitError(_denied);
      }
      db.on('users/uid-b/courses').first.emitDocs({'cb': _course('B course')});
      db.on('users/uid-b/tasks').first.emitDocs({'B task': _task('B task')});
      await pumpEventQueue();

      expect(container.read(coursesProvider).value?.single.name, 'B course');
      expect(container.read(tasksProvider).value?.single.id, 'B task');
    });

    expect(uncaught, isEmpty);
    expect(courseNames.toSet(), {'B course'});
    expect(taskIds.toSet(), {'B task'});
  });
}

class _FakeFirebaseAuth implements FirebaseAuth {
  final states = StreamController<User?>.broadcast();

  @override
  Stream<User?> authStateChanges() => states.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
