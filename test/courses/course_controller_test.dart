import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/courses/data/course_repository.dart';
import 'package:studyflow/features/courses/data/course_repository_failure.dart';
import 'package:studyflow/features/courses/domain/course_form_input.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/fake_repositories.dart';

void main() {
  final now = DateTime.utc(2026, 12, 10, 10);
  const input = CourseFormInput(
    name: 'Algorithms',
    code: '',
    instructor: '',
    creditHours: '',
    difficulty: CourseDifficulty.medium,
    color: '#635BDB',
  );

  test('creates and updates through the repository contract', () async {
    final repository = FakeCourseRepository(now: () => now);
    addTearDown(repository.close);
    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('student-a'),
        courseRepositoryProvider.overrideWithValue(repository),
        courseClockProvider.overrideWithValue(FixedClock(now)),
        courseIdGeneratorProvider.overrideWithValue(() => 'course-1'),
      ],
    );
    addTearDown(container.dispose);

    final addResult = await container
        .read(courseControllerProvider.notifier)
        .add(input, courseId: 'course-1');
    expect(addResult.isSuccess, isTrue);
    expect(repository.values.single.id, 'course-1');

    const changed = CourseFormInput(
      name: 'Advanced Algorithms',
      code: '',
      instructor: '',
      creditHours: '',
      difficulty: CourseDifficulty.hard,
      color: '#635BDB',
    );
    final updateResult = await container
        .read(courseControllerProvider.notifier)
        .update(repository.values.single, changed);
    expect(updateResult.isSuccess, isTrue);
    expect(repository.values.single.name, 'Advanced Algorithms');
  });

  test('exposes a safe failure without throwing into the UI', () async {
    final repository = _FailingCourseRepository();
    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('student-a'),
        courseRepositoryProvider.overrideWithValue(repository),
        courseClockProvider.overrideWithValue(FixedClock(now)),
        courseIdGeneratorProvider.overrideWithValue(() => 'course-1'),
      ],
    );
    addTearDown(container.dispose);

    final result = await container
        .read(courseControllerProvider.notifier)
        .add(input, courseId: 'course-1');
    expect(result.isSuccess, isFalse);
    expect(result.failure?.code, CourseRepositoryError.permissionDenied);
    expect(
      container.read(courseControllerProvider).error,
      isA<CourseRepositoryFailure>().having(
        (error) => error.code,
        'code',
        CourseRepositoryError.permissionDenied,
      ),
    );
  });

  test('converts non-Exception errors and leaves loading state', () async {
    final repository = _ErrorCourseRepository();
    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('student-a'),
        courseRepositoryProvider.overrideWithValue(repository),
        courseClockProvider.overrideWithValue(FixedClock(now)),
      ],
    );
    addTearDown(container.dispose);

    final result = await container
        .read(courseControllerProvider.notifier)
        .add(input, courseId: 'course-1');

    expect(result.failure?.code, CourseRepositoryError.unknown);
    expect(container.read(courseControllerProvider).isLoading, isFalse);
  });

  test('signed-out repository access returns the signedOut failure', () {
    final container = ProviderContainer(
      overrides: [currentUidProvider.overrideWithValue(null)],
    );
    addTearDown(container.dispose);

    expect(
      () => container.read(courseRepositoryProvider),
      throwsA(
        isA<ProviderException>().having(
          (error) => error.exception,
          'exception',
          isA<CourseRepositoryFailure>().having(
            (error) => error.code,
            'code',
            CourseRepositoryError.signedOut,
          ),
        ),
      ),
    );
  });

  test('UID change builds a fresh owner-scoped repository', () {
    var uid = 'student-a';
    final builtFor = <String>[];
    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWith((ref) => uid),
        courseRepositoryFactoryProvider.overrideWithValue((ownerUid) {
          builtFor.add(ownerUid);
          return _OwnerCourseRepository(ownerUid);
        }),
      ],
    );
    addTearDown(container.dispose);

    final first = container.read(courseRepositoryProvider);
    expect((first as _OwnerCourseRepository).uid, 'student-a');

    uid = 'student-b';
    container.invalidate(currentUidProvider);
    final second = container.read(courseRepositoryProvider);

    expect((second as _OwnerCourseRepository).uid, 'student-b');
    expect(identical(first, second), isFalse);
    expect(builtFor, ['student-a', 'student-b']);
  });
}

final class _FailingCourseRepository implements CourseRepository {
  @override
  Future<void> add(Course course) => throw const CourseRepositoryFailure(
    CourseRepositoryError.permissionDenied,
  );

  @override
  Future<void> archive(String courseId) async {}

  @override
  Future<void> restore(String courseId) async {}

  @override
  Future<void> update(Course course) async {}

  @override
  Stream<List<Course>> watchCourses({bool includeArchived = false}) =>
      const Stream.empty();
}

final class _ErrorCourseRepository implements CourseRepository {
  @override
  Future<void> add(Course course) => throw StateError('unexpected failure');

  @override
  Future<void> archive(String courseId) async {}

  @override
  Future<void> restore(String courseId) async {}

  @override
  Future<void> update(Course course) async {}

  @override
  Stream<List<Course>> watchCourses({bool includeArchived = false}) =>
      const Stream.empty();
}

final class _OwnerCourseRepository implements CourseRepository {
  const _OwnerCourseRepository(this.uid);

  final String uid;

  @override
  Future<void> add(Course course) async {}

  @override
  Future<void> archive(String courseId) async {}

  @override
  Future<void> restore(String courseId) async {}

  @override
  Future<void> update(Course course) async {}

  @override
  Stream<List<Course>> watchCourses({bool includeArchived = false}) =>
      const Stream.empty();
}
