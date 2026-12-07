import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

import 'fake_repositories.dart';
import 'model_fixtures.dart';

void main() {
  final mutationTime = DateTime.utc(2026, 12, 6, 12);

  group('FakeStudentRepository', () {
    late FakeStudentRepository repository;

    setUp(() {
      repository = FakeStudentRepository(seed: buildStudentProfile());
    });

    tearDown(() => repository.close());

    test('emits the current profile and live updates', () async {
      final stream = repository.watchProfile();
      final expectation = expectLater(
        stream,
        emitsInOrder([
          isA<StudentProfile>().having(
            (profile) => profile.fullName,
            'fullName',
            'Test Student',
          ),
          isA<StudentProfile>().having(
            (profile) => profile.fullName,
            'fullName',
            'Updated Student',
          ),
        ]),
      );

      await repository.updateProfile(
        buildStudentProfile().copyWith(fullName: 'Updated Student'),
      );

      await expectation;
    });

    test('rejects a missing profile or UID change', () async {
      final missing = FakeStudentRepository();
      addTearDown(missing.close);

      await expectLater(
        missing.updateProfile(buildStudentProfile()),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        repository.updateProfile(
          buildStudentProfile().copyWith(uid: 'another-student'),
        ),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('FakeCourseRepository', () {
    late FakeCourseRepository repository;

    setUp(() {
      repository = FakeCourseRepository(
        now: () => mutationTime,
        seed: [buildCourse()],
      );
    });

    tearDown(() => repository.close());

    test(
      'filters archived courses while preserving them for history',
      () async {
        expect(await repository.watchCourses().first, hasLength(1));

        await repository.archive('course-1');

        expect(await repository.watchCourses().first, isEmpty);
        final allCourses = await repository
            .watchCourses(includeArchived: true)
            .first;
        expect(allCourses.single.isArchived, isTrue);
        expect(allCourses.single.archivedAt, mutationTime);

        await repository.restore('course-1');

        final restored = (await repository.watchCourses().first).single;
        expect(restored.isArchived, isFalse);
        expect(restored.archivedAt, isNull);
      },
    );

    test('supports add and update through the abstract contract', () async {
      final added = buildCourse(id: 'course-2');
      await repository.add(added);
      await repository.update(added.copyWith(name: 'Updated Course'));

      final courses = await repository.watchCourses().first;
      expect(courses, hasLength(2));
      expect(
        courses.singleWhere((course) => course.id == 'course-2').name,
        'Updated Course',
      );
    });

    test('emits live updates and orders courses by name then ID', () async {
      final stream = repository.watchCourses();
      final expectation = expectLater(
        stream,
        emitsInOrder([
          predicate<List<Course>>(
            (courses) =>
                courses.map((course) => course.id).toList().join() ==
                'course-1',
          ),
          predicate<List<Course>>(
            (courses) =>
                courses.map((course) => course.id).toList().join(',') ==
                'course-2,course-1',
          ),
        ]),
      );

      await repository.add(buildCourse(id: 'course-2', name: 'Algorithms'));

      await expectation;
    });
  });

  group('FakeTaskRepository', () {
    late FakeTaskRepository repository;

    setUp(() {
      repository = FakeTaskRepository(
        now: () => mutationTime,
        seed: [buildAcademicTask()],
      );
    });

    tearDown(() => repository.close());

    test('delete is soft and keeps task history available', () async {
      await repository.delete('task-1');

      expect(await repository.watchTasks().first, isEmpty);
      final allTasks = await repository.watchTasks(includeDeleted: true).first;
      expect(allTasks.single.deletedAt, mutationTime);
    });

    test('complete changes task state without changing workload', () async {
      await repository.complete('task-1');

      final completed = (await repository.watchTasks().first).single;
      expect(completed.status, AcademicTaskStatus.completed);
      expect(completed.completedAt, mutationTime);
      expect(completed.remainingMinutes, 180);
    });

    test('supports add and update through the abstract contract', () async {
      final added = buildAcademicTask(id: 'task-2');
      await repository.add(added);
      await repository.update(added.copyWith(title: 'Updated Task'));

      final tasks = await repository.watchTasks().first;
      expect(tasks, hasLength(2));
      expect(
        tasks.singleWhere((task) => task.id == 'task-2').title,
        'Updated Task',
      );
    });

    test('emits live updates and orders tasks by deadline then ID', () async {
      final earlier = buildAcademicTask(
        id: 'task-2',
        taskDeadline: deadline.subtract(const Duration(days: 1)),
      );
      final stream = repository.watchTasks();
      final expectation = expectLater(
        stream,
        emitsInOrder([
          predicate<List<AcademicTask>>(
            (tasks) => tasks.map((task) => task.id).toList().join() == 'task-1',
          ),
          predicate<List<AcademicTask>>(
            (tasks) =>
                tasks.map((task) => task.id).toList().join(',') ==
                'task-2,task-1',
          ),
        ]),
      );

      await repository.add(earlier);

      await expectation;
    });

    test('complete is idempotent and rejects deleted tasks', () async {
      await repository.complete('task-1');
      final completedAt = repository.values.single.completedAt;

      await repository.complete('task-1');

      expect(repository.values.single.completedAt, completedAt);

      final deletedRepository = FakeTaskRepository(
        now: () => mutationTime,
        seed: [buildAcademicTask(deletedAt: mutationTime)],
      );
      addTearDown(deletedRepository.close);

      expect(
        () => deletedRepository.complete('task-1'),
        throwsA(isA<StateError>()),
      );
    });
  });
}
