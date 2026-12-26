import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../../../core/utils/account_data.dart';
import '../../../models/timetable_class.dart';
import '../../auth/providers/auth_providers.dart';
import '../../courses/providers/course_providers.dart';
import '../data/class_repository.dart';
import '../data/firebase_class_repository.dart';
import '../domain/timetable.dart';
import 'availability_providers.dart';

/// The signed-in student's [ClassRepository] (SF-014). Watches
/// [currentUidProvider], so it is rebuilt for another account (SF-009 rule).
/// Tests override it with a fake.
final classRepositoryProvider = Provider<ClassRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) {
    throw StateError('The timetable needs a signed-in student.');
  }
  return FirebaseClassRepository(
    firestore: ref.watch(firestoreProvider),
    uid: uid,
    clock: ref.watch(calendarClockProvider),
  );
});

/// One account's classes (SFP-48). Invalidate it to retry a read.
final timetableClassesOf = StreamProvider.autoDispose
    .family<List<TimetableClass>, ClassRepository>(
      (ref, repository) => repository.watchClasses(),
    );

/// Every stored class, in weekday/start order (archived courses included).
final timetableClassesProvider =
    Provider.autoDispose<AsyncValue<List<TimetableClass>>>(
      (ref) => watchAccountData(
        ref,
        classRepositoryProvider,
        timetableClassesOf.call,
      ),
    );

/// IDs of the student's active courses, or null while they cannot be read
/// (then nothing is filtered out).
final activeCourseIdsProvider = Provider.autoDispose<Set<String>?>((ref) {
  final courses = ref.watch(coursesProvider);
  return courses.hasValue && !courses.hasError
      ? {for (final course in courses.value!) course.id}
      : null;
});

/// The timetable the student sees, the calendar shows and the planner
/// avoids: classes of archived courses are hidden (their history stays).
final visibleClassesProvider =
    Provider.autoDispose<AsyncValue<List<TimetableClass>>>((ref) {
      final active = ref.watch(activeCourseIdsProvider);
      return ref
          .watch(timetableClassesProvider)
          .whenData(
            (classes) => [
              for (final c in classes)
                if (active == null || active.contains(c.courseId)) c,
            ],
          );
    });

/// Safe message for a failed class save or delete.
const timetableErrorMessage =
    'Could not save your timetable. Check your connection and try again.';

/// Result of [TimetableController.save].
enum ClassSaveResult { saved, conflict, failed }

final timetableControllerProvider =
    NotifierProvider.autoDispose<TimetableController, AsyncValue<void>>(
      TimetableController.new,
    );

/// Writes classes for S14. Re-checks conflicts against the latest stored
/// classes right before saving, so a class that overlaps another is never
/// written even if the form's view was stale.
class TimetableController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() {
    ref.watch(currentUidProvider);
    lastConflict = null;
    return const AsyncData(null);
  }

  /// The overlapping class found by the last [save], if any.
  TimetableClass? lastConflict;

  Future<ClassSaveResult> save(
    TimetableClass timetableClass, {
    required bool isNew,
  }) async {
    if (state.isLoading) return ClassSaveResult.failed;
    state = const AsyncLoading();
    lastConflict = null;
    final ref = this.ref; // Unmounted once the account changes.
    try {
      final repository = ref.read(classRepositoryProvider);
      final stored = await readAccountData(
        ref,
        timetableClassesOf(repository).future,
      );
      final clash = findClassConflict(
        timetableClass,
        stored,
        activeCourseIds: ref.read(activeCourseIdsProvider),
      );
      if (clash != null) {
        lastConflict = clash;
        if (ref.mounted) state = const AsyncData(null);
        return ClassSaveResult.conflict;
      }
      await (isNew
          ? repository.add(timetableClass)
          : repository.update(timetableClass));
      if (ref.mounted) state = const AsyncData(null);
      return ClassSaveResult.saved;
    } catch (error, stack) {
      if (ref.mounted) state = AsyncError(error, stack);
      return ClassSaveResult.failed;
    }
  }

  Future<bool> delete(String classId) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    final ref = this.ref; // Unmounted once the account changes.
    try {
      await ref.read(classRepositoryProvider).delete(classId);
      if (ref.mounted) state = const AsyncData(null);
      return true;
    } catch (error, stack) {
      if (ref.mounted) state = AsyncError(error, stack);
      return false;
    }
  }
}
