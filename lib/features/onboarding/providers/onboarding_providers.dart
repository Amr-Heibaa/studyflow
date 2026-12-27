import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/account_data.dart';
import '../../../models/academic_enums.dart';
import '../../../models/student_profile.dart';
import '../../../models/study_availability.dart';
import '../../auth/providers/auth_providers.dart';
import '../../calendar/providers/availability_providers.dart';
import '../../courses/data/course_repository_failure.dart';
import '../../courses/domain/course_form_input.dart';
import '../../courses/providers/course_providers.dart';
import '../../planner/presentation/planner_availability_input.dart';
import '../../profile/data/student_repository.dart';
import '../../profile/providers/profile_providers.dart';
import '../../settings/providers/settings_providers.dart';
import '../domain/setup_defaults.dart';

/// Whether the signed-in student still has first-time setup (S04) ahead.
enum FirstTimeSetup {
  /// The profile is still loading (the gate shows the splash).
  checking,

  /// `onboardingCompleted` is false: show first-time setup.
  required,

  /// Setup was finished or skipped, or the profile could not be read: show
  /// the tab shell. Setup never traps a student.
  done,
}

/// Read by `authStatusProvider` (SF-009/SF-010). Tests may override it.
final firstTimeSetupProvider = Provider<FirstTimeSetup>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return FirstTimeSetup.checking;
  final profile = ref.watch(studentProfileProvider);
  // A profile that is read again keeps its answer: the splash would take away
  // the open screens and whatever was typed in them (SFP-38). Known limit: a
  // profile that never loaded has no answer to keep.
  if (profile.isLoading && profile.value?.uid != uid) {
    return FirstTimeSetup.checking;
  }
  final failed = profile.hasError && !profile.isLoading;
  final value = failed ? null : profile.value;
  return value != null && value.uid == uid && !value.onboardingCompleted
      ? FirstTimeSetup.required
      : FirstTimeSetup.done;
});

/// Whether plan generation has what it needs (SF-010). Only the planner
/// (SF-025) should consult it; skipping setup blocks nothing else.
final planningSetupProvider =
    Provider.autoDispose<AsyncValue<PlanningSetupStatus>>((ref) {
      final weekly = ref.watch(weeklyAvailabilityProvider);
      final overrides = ref.watch(plannerHorizonOverridesProvider);
      return combineAccountData(
        [weekly, overrides],
        () => PlanningSetupStatus.evaluate(
          weekly: weekly.requireValue,
          overrides: overrides.requireValue,
        ),
      );
    });

/// Safe message for a failed setup step.
const setupErrorMessage =
    'Could not save this step. Check your connection and try again.';

/// A course typed in the setup step and not saved yet. The ID (from
/// `courseIdGeneratorProvider`) is fixed when the course is added to the
/// list, so a retried save reuses it.
final class SetupCourseDraft {
  const SetupCourseDraft({
    required this.id,
    required this.name,
    required this.code,
    required this.color,
  });

  final String id;
  final String name;
  final String code;
  final String color;
}

final onboardingControllerProvider =
    NotifierProvider.autoDispose<OnboardingController, AsyncValue<void>>(
      OnboardingController.new,
    );

/// Saves each S04 step through the shared repositories. Every step writes
/// only what the student changed, so preferences and availability stored
/// earlier are never overwritten with defaults.
class OnboardingController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() {
    ref.watch(currentUidProvider);
    return const AsyncData(null);
  }

  /// Step 1: name and optional university (blank = not set).
  Future<bool> saveAbout({
    required String fullName,
    required String? university,
  }) => _run(() async {
    final repository = ref.read(studentRepositoryProvider);
    final current = await _profile(repository);
    final trimmed = university?.trim();
    final next = current.copyWith(
      fullName: fullName.trim(),
      university: trimmed == null || trimmed.isEmpty ? null : trimmed,
    );
    if (next.fullName == current.fullName &&
        next.university == current.university) {
      return;
    }
    await repository.updateProfile(next);
  });

  /// Step 2: adds [drafts] one by one and reports each saved ID through
  /// [onSaved], so a failed save keeps only the unsaved ones for a retry.
  Future<bool> addCourses(
    List<SetupCourseDraft> drafts, {
    required void Function(String id) onSaved,
  }) => _run(() async {
    final repository = ref.read(courseRepositoryProvider);
    for (final draft in drafts) {
      // Built by the SF-011 course form input, so setup and S08 create
      // courses the same way.
      final course = CourseFormInput(
        name: draft.name,
        code: draft.code,
        instructor: '',
        creditHours: '',
        difficulty: CourseDifficulty.medium,
        color: draft.color,
      ).createCourse(id: draft.id, now: ref.read(courseClockProvider).now());
      try {
        await repository.add(course);
      } on CourseRepositoryFailure catch (failure) {
        // A retry reuses the draft's ID: if the earlier attempt was stored
        // after all, the course is already saved.
        if (failure.code != CourseRepositoryError.alreadyExists) rethrow;
      }
      onSaved(draft.id);
    }
  });

  /// Step 3: saves the weekly days when they differ from the stored ones.
  Future<bool> saveWeekly(StudyAvailability next) => _run(() async {
    final repository = ref.read(availabilityRepositoryProvider);
    final current = await readAccountData(
      ref,
      weeklyAvailabilityOf(repository).future,
    );
    final unchanged = [
      for (var day = DateTime.monday; day <= DateTime.sunday; day++) day,
    ].every((day) => _sameSlots(current, next, day));
    if (unchanged) return;
    await repository.updateWeekly(next);
  });

  /// Step 4: saves session, break and daily limit when they changed. Theme
  /// and reminder settings are kept as stored.
  Future<bool> savePreferences({
    required int sessionMinutes,
    required int breakMinutes,
    required int dailyLimitMinutes,
  }) => _run(() async {
    final repository = ref.read(settingsRepositoryProvider);
    final current = await readAccountData(
      ref,
      userSettingsOf(repository).future,
    );
    if (current.sessionMinutes == sessionMinutes &&
        current.breakMinutes == breakMinutes &&
        current.dailyLimitMinutes == dailyLimitMinutes) {
      return;
    }
    await repository.updateSettings(
      current.copyWith(
        sessionMinutes: sessionMinutes,
        breakMinutes: breakMinutes,
        dailyLimitMinutes: dailyLimitMinutes,
      ),
    );
  });

  /// Finish or skip: sets `onboardingCompleted` and nothing else, so the
  /// gate opens the tab shell and setup is not shown again.
  Future<bool> complete() => _run(() async {
    final repository = ref.read(studentRepositoryProvider);
    final current = await _profile(repository);
    if (current.onboardingCompleted) return;
    await repository.updateProfile(current.copyWith(onboardingCompleted: true));
  });

  Future<StudentProfile> _profile(StudentRepository repository) async {
    final profile = await readAccountData(
      ref,
      studentProfileOf(repository).future,
    );
    if (profile == null) throw StateError('Student profile does not exist.');
    return profile;
  }

  Future<bool> _run(Future<void> Function() action) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    final ref = this.ref; // Unmounted once the account changes.
    try {
      await action();
      if (ref.mounted) state = const AsyncData(null);
      return true;
    } catch (error, stack) {
      if (ref.mounted) state = AsyncError(error, stack);
      return false;
    }
  }

  static bool _sameSlots(StudyAvailability a, StudyAvailability b, int day) {
    final left = a.slotsFor(day);
    final right = b.slotsFor(day);
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (left[i].startMinute != right[i].startMinute ||
          left[i].endMinute != right[i].endMinute) {
        return false;
      }
    }
    return true;
  }
}
