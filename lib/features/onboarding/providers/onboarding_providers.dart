import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/clock.dart';
import '../../../models/academic_enums.dart';
import '../../../models/course.dart';
import '../../../models/student_profile.dart';
import '../../../models/study_availability.dart';
import '../../auth/providers/auth_providers.dart';
import '../../calendar/providers/availability_providers.dart';
import '../../courses/providers/course_providers.dart';
import '../../planner/presentation/planner_availability_input.dart';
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
  if (profile.isLoading) return FirstTimeSetup.checking;
  final value = profile.hasError ? null : profile.value;
  return value != null && value.uid == uid && !value.onboardingCompleted
      ? FirstTimeSetup.required
      : FirstTimeSetup.done;
});

/// Whether plan generation has what it needs (SF-010). Only the planner
/// (SF-025) should consult it; skipping setup blocks nothing else.
final planningSetupProvider = FutureProvider<PlanningSetupStatus>((ref) async {
  final weekly = await ref.watch(weeklyAvailabilityProvider.future);
  final overrides = await ref.watch(plannerHorizonOverridesProvider.future);
  return PlanningSetupStatus.evaluate(weekly: weekly, overrides: overrides);
});

/// The student's active courses, for the setup course step. Comes from the
/// shared [courseRepositoryProvider] (SF-011 supplies the implementation).
final setupActiveCoursesProvider = StreamProvider<List<Course>>(
  (ref) => ref.watch(courseRepositoryProvider).watchCourses(),
);

/// Time source for course timestamps written by setup. Tests override it.
final setupClockProvider = Provider<Clock>((ref) => const SystemClock());

/// Safe message for a failed setup step.
const setupErrorMessage =
    'Could not save this step. Check your connection and try again.';

/// A course typed in the setup step and not saved yet. The ID is fixed when
/// the course is added to the list, so a retried save reuses it.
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
  AsyncValue<void> build() => const AsyncData(null);

  /// Step 1: name and optional university (blank = not set).
  Future<bool> saveAbout({
    required String fullName,
    required String? university,
  }) => _run(() async {
    final current = await _profile();
    final trimmed = university?.trim();
    final next = current.copyWith(
      fullName: fullName.trim(),
      university: trimmed == null || trimmed.isEmpty ? null : trimmed,
    );
    if (next.fullName == current.fullName &&
        next.university == current.university) {
      return;
    }
    await ref.read(studentRepositoryProvider).updateProfile(next);
  });

  /// Step 2: adds [drafts] one by one and reports each saved ID through
  /// [onSaved], so a failed save keeps only the unsaved ones for a retry.
  Future<bool> addCourses(
    List<SetupCourseDraft> drafts, {
    required void Function(String id) onSaved,
  }) => _run(() async {
    final repository = ref.read(courseRepositoryProvider);
    for (final draft in drafts) {
      final now = ref.read(setupClockProvider).now().toUtc();
      await repository.add(
        Course(
          id: draft.id,
          name: draft.name,
          code: draft.code,
          difficulty: CourseDifficulty.medium,
          color: draft.color,
          isArchived: false,
          createdAt: now,
          updatedAt: now,
        ),
      );
      onSaved(draft.id);
    }
  });

  /// Step 3: saves the weekly days when they differ from the stored ones.
  Future<bool> saveWeekly(StudyAvailability next) => _run(() async {
    final current = await ref.read(weeklyAvailabilityProvider.future);
    final unchanged = [
      for (var day = DateTime.monday; day <= DateTime.sunday; day++) day,
    ].every((day) => _sameSlots(current, next, day));
    if (unchanged) return;
    await ref.read(availabilityRepositoryProvider).updateWeekly(next);
  });

  /// Step 4: saves session, break and daily limit when they changed. Theme
  /// and reminder settings are kept as stored.
  Future<bool> savePreferences({
    required int sessionMinutes,
    required int breakMinutes,
    required int dailyLimitMinutes,
  }) => _run(() async {
    final current = await ref.read(userSettingsProvider.future);
    if (current.sessionMinutes == sessionMinutes &&
        current.breakMinutes == breakMinutes &&
        current.dailyLimitMinutes == dailyLimitMinutes) {
      return;
    }
    await ref
        .read(settingsRepositoryProvider)
        .updateSettings(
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
    final current = await _profile();
    if (current.onboardingCompleted) return;
    await ref
        .read(studentRepositoryProvider)
        .updateProfile(current.copyWith(onboardingCompleted: true));
  });

  Future<StudentProfile> _profile() async {
    final profile = await ref.read(studentProfileProvider.future);
    if (profile == null) throw StateError('Student profile does not exist.');
    return profile;
  }

  Future<bool> _run(Future<void> Function() action) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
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
