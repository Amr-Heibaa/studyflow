import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../../../core/utils/account_data.dart';
import '../../../core/utils/clock.dart';
import '../../../models/course.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/course_repository.dart';
import '../data/course_repository_failure.dart';
import '../data/firebase_course_repository.dart';
import '../domain/course_form_input.dart';

typedef CourseIdGenerator = String Function();
typedef CourseRepositoryFactory = CourseRepository Function(String uid);

// Disables automatic provider retries.
Duration? _noRetry(int retryCount, Object error) => null;

final courseClockProvider = Provider<Clock>((ref) => const SystemClock());

final courseIdGeneratorProvider = Provider<CourseIdGenerator>((ref) {
  final random = Random.secure();
  const alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  return () => List.generate(
    20,
    (_) => alphabet[random.nextInt(alphabet.length)],
  ).join();
});

final courseRepositoryFactoryProvider = Provider<CourseRepositoryFactory>((
  ref,
) {
  final firestore = ref.watch(firestoreProvider);
  final clock = ref.watch(courseClockProvider);
  return (uid) => FirebaseCourseRepository(firestore, clock, uid: uid);
});

/// Rebuilds the repository and closes old streams when the account changes.
final courseRepositoryProvider = Provider<CourseRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) {
    throw const CourseRepositoryFailure(CourseRepositoryError.signedOut);
  }
  return ref.watch(courseRepositoryFactoryProvider)(uid);
});

/// One account's active courses (SFP-48). Invalidate it to retry a read.
final coursesOf = StreamProvider.autoDispose
    .family<List<Course>, CourseRepository>(
      (ref, repository) => repository.watchCourses(),
      retry: _noRetry,
    );

/// One account's active and archived courses (SFP-48). Invalidate it to retry
/// a read.
final allCoursesOf = StreamProvider.autoDispose
    .family<List<Course>, CourseRepository>(
      (ref, repository) => repository.watchCourses(includeArchived: true),
      retry: _noRetry,
    );

final coursesProvider = Provider.autoDispose<AsyncValue<List<Course>>>(
  (ref) => watchAccountData(ref, courseRepositoryProvider, coursesOf.call),
);

final archivedCoursesProvider = Provider.autoDispose<AsyncValue<List<Course>>>(
  (ref) => watchAccountData(ref, courseRepositoryProvider, allCoursesOf.call)
      .whenData(
        (courses) =>
            List.unmodifiable(courses.where((course) => course.isArchived)),
      ),
);

final courseControllerProvider =
    NotifierProvider.autoDispose<CourseController, AsyncValue<void>>(
      CourseController.new,
      retry: _noRetry,
    );

class CourseController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() {
    ref.watch(currentUidProvider);
    return const AsyncData(null);
  }

  // Creates a course through the repository.
  Future<CourseActionResult> add(
    CourseFormInput input, {
    required String courseId,
  }) async {
    final now = ref.read(courseClockProvider).now();
    final course = input.createCourse(id: courseId, now: now);
    return _run(() => ref.read(courseRepositoryProvider).add(course));
  }

  // Saves the edited course through the repository.
  Future<CourseActionResult> update(
    Course existing,
    CourseFormInput input,
  ) async {
    final updated = input.updateCourse(
      existing,
      now: ref.read(courseClockProvider).now(),
    );
    return _run(() => ref.read(courseRepositoryProvider).update(updated));
  }

  // Requests course archiving.
  Future<CourseActionResult> archive(String courseId) =>
      _run(() => ref.read(courseRepositoryProvider).archive(courseId));

  // Requests course restoration.
  Future<CourseActionResult> restore(String courseId) =>
      _run(() => ref.read(courseRepositoryProvider).restore(courseId));

  // Clears the current controller error.
  void clearError() {
    if (state.hasError) state = const AsyncData(null);
  }

  // Runs an action and reports its loading or result state.
  Future<CourseActionResult> _run(Future<void> Function() action) async {
    if (state.isLoading) {
      return const CourseActionResult.failure(
        CourseRepositoryFailure(CourseRepositoryError.unknown),
      );
    }
    state = const AsyncLoading();
    final ref = this.ref; // Unmounted once the account changes.
    try {
      await action();
      if (ref.mounted) state = const AsyncData(null);
      return const CourseActionResult.success();
    } on CourseRepositoryFailure catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return CourseActionResult.failure(error);
    } on Object catch (_, stackTrace) {
      const failure = CourseRepositoryFailure(CourseRepositoryError.unknown);
      if (ref.mounted) {
        state = AsyncError(failure, stackTrace);
      }
      return const CourseActionResult.failure(failure);
    }
  }
}

final class CourseActionResult {
  const CourseActionResult.success() : failure = null;

  const CourseActionResult.failure(this.failure);

  final CourseRepositoryFailure? failure;

  bool get isSuccess => failure == null;
}
