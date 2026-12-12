import 'dart:math';

import '../../../models/availability_override.dart';
import '../../../models/calendar_validation.dart';
import '../../../models/minute_range.dart';
import '../../../models/study_availability.dart';

/// Pure choices and checks for first-time setup (S04, SF-010), taken from
/// the approved V1.2 prototype. No Flutter or Firebase imports.
abstract final class SetupDefaults {
  /// Focus-session chips (minutes).
  static const sessionChoices = [25, 45, 50, 60, 90];

  /// Break chips (minutes).
  static const breakChoices = [5, 10, 15, 20];

  /// Daily-limit chips (minutes).
  static const dailyLimitChoices = [120, 180, 240, 300, 360];

  /// Time a day gets when the student switches it on: 18:00–21:00 on
  /// weekdays and 10:00–13:00 at the weekend. Exact times are edited later
  /// in Study availability (S15).
  static MinuteRange studySlotFor(int isoWeekday) =>
      isoWeekday >= DateTime.saturday
      ? MinuteRange(10 * 60, 13 * 60)
      : MinuteRange(18 * 60, 21 * 60);

  /// [choices] plus [current] when the stored value is not one of them, so
  /// an earlier choice is never hidden.
  static List<int> choicesWith(List<int> choices, int current) =>
      choices.contains(current) ? choices : ([...choices, current]..sort());
}

/// Course colours offered in the prototype, as `#RRGGBB`. A course added in
/// setup takes the next one in turn; the student changes it later in S08.
const setupCourseColors = [
  '#635BDB',
  '#0369A1',
  '#C2410C',
  '#047857',
  '#BE185D',
  '#7C3AED',
  '#B45309',
  '#475569',
];

/// Course checks used by the setup step (prototype rules).
abstract final class SetupCourseRules {
  static const maxNameLength = 100;
  static final _code = RegExp(r'^[A-Z]{2,4}\d{3}$');

  /// Upper case with spaces removed, e.g. "csc 422" → "CSC422".
  static String normalizeCode(String code) =>
      code.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');

  static String? name(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Enter the course name.';
    if (name.length > maxNameLength) {
      return 'Use at most $maxNameLength characters.';
    }
    return null;
  }

  /// [takenCodes] are the normalized codes of the student's active courses
  /// and of the courses already added in this step.
  static String? code(String? value, Iterable<String> takenCodes) {
    final code = normalizeCode(value ?? '');
    if (code.isEmpty) return 'Enter the code.';
    if (!_code.hasMatch(code)) return 'Use a format like CSC422.';
    if (takenCodes.contains(code)) return 'Already added.';
    return null;
  }
}

/// Generates a 20-character document ID like Firestore's automatic IDs, so a
/// course can be created through `CourseRepository.add`, which takes the ID
/// from the model.
String newCourseId([Random? random]) {
  const alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  final source = random ?? Random.secure();
  return String.fromCharCodes(
    List.generate(
      20,
      (_) => alphabet.codeUnitAt(source.nextInt(alphabet.length)),
    ),
  );
}

/// Whether the planner has the inputs it needs (SF-010: an incomplete setup
/// blocks only plan generation). The planner (SF-025) shows [missing] instead
/// of generating while [canGeneratePlan] is false; nothing else is blocked.
final class PlanningSetupStatus {
  const PlanningSetupStatus({required this.hasStudyTime});

  /// [overrides] are the upcoming dated changes inside the planning horizon.
  factory PlanningSetupStatus.evaluate({
    required StudyAvailability weekly,
    required Iterable<AvailabilityOverride> overrides,
  }) {
    final weeklyTime = [for (var day = isoMonday; day <= isoSunday; day++) day]
        .any((day) => weekly.slotsFor(day).isNotEmpty);
    final datedTime = overrides.any(
      (change) => change.availableSlots?.isNotEmpty ?? false,
    );
    return PlanningSetupStatus(hasStudyTime: weeklyTime || datedTime);
  }

  /// At least one weekly slot, or a dated change that adds time.
  final bool hasStudyTime;

  bool get canGeneratePlan => hasStudyTime;

  /// Student-facing reasons generation is blocked (empty when it is not).
  List<String> get missing => [
    if (!hasStudyTime) 'Add your study availability',
  ];
}
