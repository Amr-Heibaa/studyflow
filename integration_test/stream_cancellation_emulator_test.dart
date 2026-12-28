// SFP-46: cancelling the course and task streams against the local Firebase
// Emulator Suite. Synthetic accounts only; never runs against the cloud.
//
// Run with Auth + Firestore emulators and an Android emulator connected:
//   flutter test integration_test/stream_cancellation_emulator_test.dart

library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/courses/data/firebase_course_repository.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/tasks/data/firebase_task_repository.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const password = 'Password1';
  final run = DateTime.now().microsecondsSinceEpoch;
  final now = DateTime.utc(2026, 12, 20, 8);
  late FirebaseFirestore db;

  setUpAll(() async {
    final environment = await FirebaseBootstrap.initialize();
    expect(environment.usesEmulator, isTrue, reason: 'must never hit cloud');
    db = FirebaseFirestore.instance;
  });

  Course course(String name) => Course(
    id: 'course-1',
    name: name,
    difficulty: CourseDifficulty.medium,
    color: '#635BDB',
    isArchived: false,
    createdAt: now,
    updatedAt: now,
  );

  AcademicTask task(String title) => AcademicTask(
    id: 'task-1',
    courseId: 'course-1',
    title: title,
    type: AcademicTaskType.assignment,
    deadline: now.add(const Duration(days: 9)),
    priority: AcademicTaskPriority.high,
    estimatedMinutes: 60,
    remainingMinutes: 60,
    status: AcademicTaskStatus.pending,
    source: AcademicTaskSource.manual,
    createdAt: now,
    updatedAt: now,
  );

  /// Registers `<owner>` with one course and one task named after it.
  Future<AuthUser> register(ProviderContainer container, String owner) async {
    final user = await container
        .read(authRepositoryProvider)
        .register(
          fullName: 'Owner $owner',
          email: 'sfp46-$run-${owner.toLowerCase()}@example.test',
          password: password,
        );
    await FirebaseCourseRepository(
      db,
      const SystemClock(),
      uid: user.uid,
    ).add(course('$owner course'));
    await FirebaseTaskRepository(
      db,
      const SystemClock(),
      uid: user.uid,
    ).add(task('$owner task'));
    return user;
  }

  test(
    'cancel completes without waiting for another Firestore event',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final user = await register(container, 'Cancel');
      addTearDown(container.read(authRepositoryProvider).logout);

      final streams = <String, Stream<List<Object>>>{
        'courses': FirebaseCourseRepository(
          db,
          const SystemClock(),
          uid: user.uid,
        ).watchCourses(),
        'tasks': FirebaseTaskRepository(
          db,
          const SystemClock(),
          uid: user.uid,
        ).watchTasks(),
      };
      for (final MapEntry(key: name, value: stream) in streams.entries) {
        final loaded = Completer<void>();
        final subscription = stream.listen((items) {
          if (items.isNotEmpty && !loaded.isCompleted) loaded.complete();
        });
        await loaded.future.timeout(const Duration(seconds: 20));
        // Go idle first: a generator suspended at a yield does cancel at once.
        await Future<void>.delayed(const Duration(seconds: 1));

        await subscription.cancel().timeout(
          const Duration(seconds: 5),
          onTimeout: () =>
              fail('$name: cancel() is still waiting for an event'),
        );
      }
    },
  );

  test('sign-out and account switching leave no uncaught error', () async {
    final uncaught = <Object>[];
    AsyncError? failure;
    await runZonedGuarded(() async {
      try {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final auth = container.read(authRepositoryProvider);

        /// Waits until the app's auth provider has seen the sign-in or -out.
        Future<void> signedIn(bool expected) async {
          final seen = Completer<void>();
          final subscription = container.listen(currentUidProvider, (_, uid) {
            if ((uid != null) == expected && !seen.isCompleted) {
              seen.complete();
            }
          }, fireImmediately: true);
          await seen.future.timeout(const Duration(seconds: 20));
          subscription.close();
        }

        /// Watches the app's course and task providers until [owner]'s data
        /// has loaded, and checks that nobody else's data is among it.
        Future<List<ProviderSubscription<Object?>>> watchData(
          String owner,
        ) async {
          final loaded = Completer<void>();
          final names = <String>[];
          void check() {
            final courses = container.read(coursesProvider).value ?? const [];
            final all = container.read(taskCoursesProvider).value ?? const [];
            final tasks = container.read(tasksProvider).value ?? const [];
            names
              ..addAll(courses.map((c) => c.name))
              ..addAll(all.map((c) => c.name))
              ..addAll(tasks.map((t) => t.title));
            if ([courses, all, tasks].every((items) => items.isNotEmpty) &&
                !loaded.isCompleted) {
              loaded.complete();
            }
          }

          final subscriptions = [
            container.listen(coursesProvider, (_, _) => check()),
            container.listen(taskCoursesProvider, (_, _) => check()),
            container.listen(tasksProvider, (_, _) => check()),
          ];
          check();
          await loaded.future.timeout(const Duration(seconds: 20));
          expect(names.toSet(), {'$owner course', '$owner task'});
          return subscriptions;
        }

        final userA = await register(container, 'A');
        await auth.logout();
        await register(container, 'B');
        await auth.logout();

        for (final owner in ['A', 'B', 'A']) {
          await auth.login(
            email: 'sfp46-$run-${owner.toLowerCase()}@example.test',
            password: password,
          );
          await signedIn(true);
          final screens = await watchData(owner);
          if (owner == 'B') {
            await expectLater(
              db
                  .doc('users/${userA.uid}/courses/course-1')
                  .get(const GetOptions(source: Source.server)),
              throwsA(
                isA<FirebaseException>().having(
                  (e) => e.code,
                  'code',
                  'permission-denied',
                ),
              ),
            );
          }
          await auth.logout();
          await signedIn(false);
          // The auth gate removes the signed-in screens.
          for (final screen in screens) {
            screen.close();
          }
          // The server rejects the old listeners within this time (about
          // 0.2 s in the SFP-46 logs); an error would arrive uncaught here.
          await Future<void>.delayed(const Duration(seconds: 3));
        }
      } on Object catch (error, stackTrace) {
        failure = AsyncError(error, stackTrace);
      }
    }, (error, _) => uncaught.add(error));
    if (failure case final AsyncError failed) {
      Error.throwWithStackTrace(failed.error, failed.stackTrace);
    }

    expect(uncaught, isEmpty);
  });
}
