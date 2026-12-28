import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/account_data.dart';
import '../../../models/models.dart';
import '../../calendar/domain/calendar_events.dart' show todayIn;
import '../../calendar/providers/availability_providers.dart';
import '../../calendar/providers/calendar_providers.dart';
import '../../calendar/providers/timetable_providers.dart';
import '../../courses/providers/course_providers.dart';
import '../../onboarding/domain/setup_defaults.dart';
import '../../onboarding/providers/onboarding_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../../settings/providers/settings_providers.dart';
import '../../study_tracking/providers/study_tracking_providers.dart';
import '../../tasks/providers/task_providers.dart';
import '../data/planner_profile_time.dart';
import '../data/planner_snapshot.dart';
import '../domain/missed_sessions.dart';
import '../domain/planner_input.dart';
import '../domain/time_slot.dart';
import 'planner_providers.dart';

/// The data used by the planner screens.
class PlannerView {
  const PlannerView({
    required this.now,
    required this.timeZone,
    required this.today,
    required this.sessions,
    required this.tasks,
    required this.courses,
    required this.state,
    required this.dailyLimitMinutes,
    required this.setup,
  });

  final DateTime now;
  final String timeZone;

  final LocalDate today;

  final List<StudySession> sessions;
  final Map<String, AcademicTask> tasks;
  final Map<String, Course> courses;
  final PlannerState state;
  final int dailyLimitMinutes;
  final PlanningSetupStatus setup;

  List<LocalDate> get days => [
    for (var i = 0; i < PlanInput.horizonDays; i++) today.addDays(i),
  ];

  /// The session time in the student's time zone.
  TimeSlot localSlot(StudySession session) => TimeSlot(
    profileWallTime(session.startAt, timeZone),
    profileWallTime(session.endAt, timeZone),
  );

  List<StudySession> sessionsOn(LocalDate date) => [
    for (final s in sessions)
      if (s.status != SessionStatus.cancelled &&
          LocalDate.fromDateTime(profileWallTime(s.startAt, timeZone)) == date)
        s,
  ];

  /// The time passed without studying.
  bool isMissed(StudySession s) => isSessionMissed(s, now);

  List<StudySession> activeSessionsOn(LocalDate date) => [
    for (final s in sessionsOn(date))
      if (!isMissed(s)) s,
  ];

  /// Only future sessions can be moved.
  bool canMove(StudySession s) =>
      s.status == SessionStatus.planned && !s.startAt.isBefore(now);

  String taskTitle(String taskId) => tasks[taskId]?.title ?? 'Removed task';

  /// The data changed after the plan was generated.
  bool get isOutOfDate =>
      state.planRevision > 0 &&
      state.inputRevision != state.generatedFromInputRevision;

  /// Missed sessions with work still left.
  List<StudySession> get missedSessions => [
    for (final s in sessions)
      if (isMissed(s) &&
          missingNeedsNewPlan(
            s,
            task: tasks[s.taskId],
            lastAcceptedAt: state.lastAcceptedAt,
          ))
        s,
  ];

  /// True if a new plan is needed.
  bool get needsReplan =>
      state.planRevision > 0 && (isOutOfDate || missedSessions.isNotEmpty);
}

/// Loads the data for the planner screens.
final plannerViewProvider = Provider.autoDispose<AsyncValue<PlannerView>>((
  ref,
) {
  final zone = ref.watch(calendarTimeZoneProvider);
  final tasks = ref.watch(tasksProvider);
  final courses = ref.watch(taskCoursesProvider);
  final settings = ref.watch(userSettingsProvider);
  final setup = ref.watch(planningSetupProvider);
  final state = ref.watch(plannerStateProvider);
  final now = ref.watch(plannerClockProvider).now().toUtc();
  final today = LocalDate.fromDateTime(now);
  final sessions = ref.watch(
    studySessionsProvider((
      from: sessionWindowFor(today.addDays(-14)).from,
      to: sessionWindowFor(today).to,
    )),
  );
  // Update when the next session ends.
  final nextEnd = [
    for (final s in sessions.value ?? const <StudySession>[])
      if (s.status == SessionStatus.planned && s.endAt.isAfter(now)) s.endAt,
  ].fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
  if (nextEnd != null) {
    final timer = Timer(nextEnd.difference(now), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  return combineAccountData(
    [zone, tasks, courses, settings, setup, state, sessions],
    () => PlannerView(
      now: now,
      timeZone: zone.requireValue,
      today: todayIn(now, zone.requireValue),
      sessions: sessions.requireValue,
      tasks: {for (final t in tasks.requireValue) t.id: t},
      courses: {for (final c in courses.requireValue) c.id: c},
      state: state.requireValue,
      dailyLimitMinutes: settings.requireValue.dailyLimitMinutes,
      setup: setup.requireValue,
    ),
  );
});

/// Sessions that no longer fit, with the reason.
final invalidSessionsProvider =
    Provider.autoDispose<AsyncValue<Map<String, String>>>((ref) {
      final view = ref.watch(plannerViewProvider);
      final classes = ref.watch(timetableClassesProvider);
      final availability = ref.watch(weeklyAvailabilityProvider);
      final settings = ref.watch(userSettingsProvider);
      final logs = ref.watch(studyLogsProvider);
      final today = view.value?.today;
      final overrides = today == null
          ? const AsyncLoading<List<AvailabilityOverride>>()
          : ref.watch(calendarOverridesProvider(today));
      return combineAccountData(
        [view, classes, availability, settings, logs, overrides],
        () {
          final v = view.requireValue;
          return PlannerSnapshot(
            state: v.state,
            timeZone: v.timeZone,
            readDay: v.today,
            tasks: v.tasks.values.toList(),
            courses: v.courses.values.toList(),
            classes: classes.requireValue,
            availability: availability.requireValue,
            overrides: overrides.requireValue,
            settings: settings.requireValue,
            sessions: v.sessions,
            logs: logs.requireValue,
          ).invalidSessions(v.now);
        },
      );
    });

/// Loads the planner data again.
void retryPlannerView(WidgetRef ref) {
  ref.invalidate(studentProfileOf);
  ref.invalidate(tasksOf);
  ref.invalidate(allCoursesOf);
  ref.invalidate(userSettingsOf);
  ref.invalidate(weeklyAvailabilityOf);
  ref.invalidate(availabilityOverridesOf);
  ref.invalidate(plannerStateOf);
  ref.invalidate(studySessionsOf);
}
