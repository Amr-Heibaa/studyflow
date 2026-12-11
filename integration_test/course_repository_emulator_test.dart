// SFP-15 (SF-011): FirebaseCourseRepository against the local Firebase
// Emulator Suite. Synthetic accounts only; never runs against the cloud.
//
// Run with Auth + Firestore emulators and an Android emulator connected:
//   flutter test integration_test/course_repository_emulator_test.dart

library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/courses/data/course_repository_failure.dart';
import 'package:studyflow/features/courses/data/firebase_course_repository.dart';
import 'package:studyflow/models/models.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseFirestore db;
  late FirebaseAuthRepository authRepository;
  final run = DateTime.now().microsecondsSinceEpoch;
  var sequence = 0;
  String email() => 'sfp15-$run-${sequence++}@example.test';
  const password = 'Password1';
  final createdAt = DateTime.utc(2026, 12, 10, 8);
  final archiveTime = DateTime.utc(2026, 12, 10, 12);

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

  test('owner CRUD, archive history and planner revision are atomic', () async {
    final user = await authRepository.register(
      fullName: 'Course Owner',
      email: email(),
      password: password,
    );
    final repository = FirebaseCourseRepository(
      db,
      FixedClock(archiveTime),
      uid: user.uid,
    );
    final original = Course(
      id: 'course-1',
      name: 'Algorithms',
      code: 'CSC220',
      difficulty: CourseDifficulty.easy,
      color: '#635BDB',
      isArchived: false,
      createdAt: createdAt,
      updatedAt: createdAt,
    );

    await repository.add(original);
    expect(
      (await repository.watchCourses().firstWhere((items) => items.isNotEmpty))
          .single,
      original,
    );
    expect(await inputRevision(db, user.uid), 0);

    final cosmetic = original.copyWith(
      name: 'Advanced Algorithms',
      updatedAt: createdAt.add(const Duration(hours: 1)),
    );
    await repository.update(cosmetic);
    expect(
      (await repository.watchCourses().firstWhere(
        (items) => items.any((course) => course.name == cosmetic.name),
      )).single.name,
      cosmetic.name,
    );
    expect(await inputRevision(db, user.uid), 0);

    final harder = cosmetic.copyWith(
      difficulty: CourseDifficulty.hard,
      updatedAt: createdAt.add(const Duration(hours: 2)),
    );
    await repository.update(harder);
    expect(await inputRevision(db, user.uid), 1);

    await repository.archive(original.id);
    expect(
      await repository.watchCourses().firstWhere((items) => items.isEmpty),
      isEmpty,
    );
    final archived =
        (await repository
                .watchCourses(includeArchived: true)
                .firstWhere((items) => items.singleOrNull?.isArchived ?? false))
            .single;
    expect(archived.isArchived, isTrue);
    expect(archived.archivedAt, archiveTime);
    expect(archived.createdAt, createdAt);
    expect(await inputRevision(db, user.uid), 2);

    // Repeating the same transition is a no-op.
    await repository.archive(original.id);
    expect(await inputRevision(db, user.uid), 2);

    await repository.restore(original.id);
    final restored = (await repository.watchCourses().firstWhere(
      (items) => items.singleOrNull?.isArchived == false,
    )).single;
    expect(restored.isArchived, isFalse);
    expect(restored.archivedAt, isNull);
    expect(restored.createdAt, createdAt);
    expect(await inputRevision(db, user.uid), 3);
  });

  test('repositories are isolated by authenticated owner path', () async {
    final userA = await authRepository.register(
      fullName: 'Owner A',
      email: email(),
      password: password,
    );
    final repositoryA = FirebaseCourseRepository(
      db,
      FixedClock(archiveTime),
      uid: userA.uid,
    );
    final courseA = Course(
      id: 'shared-id',
      name: 'Owner A Course',
      difficulty: CourseDifficulty.medium,
      color: '#0369A1',
      isArchived: false,
      createdAt: createdAt,
      updatedAt: createdAt,
    );
    await repositoryA.add(courseA);
    await authRepository.logout();

    final userB = await authRepository.register(
      fullName: 'Owner B',
      email: email(),
      password: password,
    );
    final repositoryB = FirebaseCourseRepository(
      db,
      FixedClock(archiveTime),
      uid: userB.uid,
    );
    expect(await repositoryB.watchCourses().first, isEmpty);

    final courseB = Course(
      id: 'shared-id',
      name: 'Owner B Course',
      difficulty: CourseDifficulty.hard,
      color: '#C2410C',
      isArchived: false,
      createdAt: createdAt,
      updatedAt: createdAt,
    );
    await repositoryB.add(courseB);
    expect(
      (await repositoryB.watchCourses().firstWhere(
        (items) => items.any((course) => course.name == 'Owner B Course'),
      )).single.name,
      'Owner B Course',
    );

    await expectLater(
      db
          .collection('users')
          .doc(userA.uid)
          .collection('courses')
          .doc('shared-id')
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

  test('duplicate course ID maps to alreadyExists', () async {
    final user = await authRepository.register(
      fullName: 'Duplicate Owner',
      email: email(),
      password: password,
    );
    final repository = FirebaseCourseRepository(
      db,
      FixedClock(archiveTime),
      uid: user.uid,
    );
    final course = Course(
      id: 'duplicate-id',
      name: 'Algorithms',
      difficulty: CourseDifficulty.medium,
      color: '#635BDB',
      isArchived: false,
      createdAt: createdAt,
      updatedAt: createdAt,
    );

    await repository.add(course);

    await expectLater(
      repository.add(course),
      throwsA(
        isA<CourseRepositoryFailure>().having(
          (error) => error.code,
          'code',
          CourseRepositoryError.alreadyExists,
        ),
      ),
    );
    expect(
      await repository.watchCourses().firstWhere((items) => items.isNotEmpty),
      hasLength(1),
    );
  });

  test(
    'missing planner state blocks archive without a partial write',
    () async {
      final user = await authRepository.register(
        fullName: 'Incomplete Account',
        email: email(),
        password: password,
      );
      final repository = FirebaseCourseRepository(
        db,
        FixedClock(archiveTime),
        uid: user.uid,
      );
      final course = Course(
        id: 'course-without-planner',
        name: 'Databases',
        difficulty: CourseDifficulty.hard,
        color: '#0369A1',
        isArchived: false,
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      await repository.add(course);
      await db
          .collection('users')
          .doc(user.uid)
          .collection('plannerState')
          .doc('current')
          .delete();

      await expectLater(
        repository.archive(course.id),
        throwsA(
          isA<CourseRepositoryFailure>().having(
            (error) => error.code,
            'code',
            CourseRepositoryError.accountSetupIncomplete,
          ),
        ),
      );

      final stored = await db
          .collection('users')
          .doc(user.uid)
          .collection('courses')
          .doc(course.id)
          .get();
      expect(stored.data()!['isArchived'], isFalse);
      expect(stored.data()!['archivedAt'], isNull);
    },
  );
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
