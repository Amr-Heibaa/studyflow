/// Derived state of the Home dashboard (S05, SF-033, D-054).
///
/// Nothing here reads Firestore or stores a value: every provider combines the
/// account-keyed streams (D-044), so a change of a task, class, session, log or
/// setting reaches the dashboard by itself. The totals on the "Today" and "Last
/// 7 days" cards come straight from `studyStatisticsProvider` (D-052).
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/account_data.dart';
import '../../../core/utils/time_zone_converter.dart';
import '../../../models/models.dart';
import '../../calendar/domain/calendar_events.dart' show todayIn;
import '../../calendar/providers/availability_providers.dart';
import '../../calendar/providers/calendar_providers.dart';
import '../../calendar/providers/timetable_providers.dart';
import '../../courses/providers/course_providers.dart';
import '../../onboarding/providers/onboarding_providers.dart';
import '../../planner/data/planner_profile_time.dart' show profileWallTime;
import '../../planner/domain/time_slot.dart';
import '../../planner/providers/planner_view_provider.dart';
import '../../profile/providers/profile_providers.dart';
import '../../statistics/providers/statistics_providers.dart';
import '../../tasks/providers/task_providers.dart';
import '../domain/dashboard.dart';

/// The instant the dashboard describes. One timer moves it on when time alone
/// changes something shown (see [nextDashboardRefresh]); there is no ticking
/// clock and no new read. [refreshDashboardTime] moves it after a resume.
final dashboardNowProvider = Provider.autoDispose<DateTime>((ref) {
  final now = ref.watch(calendarClockProvider).now().toUtc();
  final next = nextDashboardRefresh(
    now: now,
    timeZone: ref.watch(calendarTimeZoneProvider).value,
    tasks: ref.watch(tasksProvider).value ?? const [],
    sessions: _plannerView(ref).value?.sessions ?? const [],
  );
  if (next != null) {
    final timer = Timer(next.difference(now), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  return now;
});

/// The planner view, or its error: it throws for a time zone it cannot use.
AsyncValue<PlannerView> _plannerView(Ref ref) =>
    _guard(() => ref.watch(plannerViewProvider));

AsyncValue<T> _guard<T>(AsyncValue<T> Function() build) {
  try {
    return build();
  } catch (error, stack) {
    return AsyncError(error, stack);
  }
}

/// Date and greeting on the student's own clock.
typedef DashboardHeader = ({
  LocalDate today,
  String greeting,
  String firstName,
});

final dashboardHeaderProvider =
    Provider.autoDispose<AsyncValue<DashboardHeader>>((ref) {
      final zone = ref.watch(calendarTimeZoneProvider);
      final profile = ref.watch(studentProfileProvider);
      final now = ref.watch(dashboardNowProvider);
      return _guard(
        () => combineAccountData([zone, profile], () {
          final local = TimeZoneConverter.utcToLocal(now, zone.requireValue);
          final name = profile.requireValue?.fullName.trim() ?? '';
          return (
            today: LocalDate.fromDateTime(local),
            greeting: greetingAt(local.hour),
            firstName: name.split(RegExp(r'\s+')).first,
          );
        }),
      );
    });

final dashboardClassesProvider =
    Provider.autoDispose<AsyncValue<DashboardClasses>>((ref) {
      final zone = ref.watch(calendarTimeZoneProvider);
      final courses = ref.watch(coursesProvider);
      final classes = ref.watch(timetableClassesProvider);
      final now = ref.watch(dashboardNowProvider);
      return _guard(
        () => combineAccountData(
          [zone, courses, classes],
          () => DashboardClasses.of(
            classes: classes.requireValue,
            courses: courses.requireValue,
            now: now,
            timeZone: zone.requireValue,
          ),
        ),
      );
    });

final dashboardDeadlinesProvider =
    Provider.autoDispose<AsyncValue<DashboardDeadlines>>((ref) {
      final zone = ref.watch(calendarTimeZoneProvider);
      final courses = ref.watch(coursesProvider);
      final tasks = ref.watch(tasksProvider);
      final now = ref.watch(dashboardNowProvider);
      return _guard(
        () => combineAccountData(
          [zone, courses, tasks],
          () => DashboardDeadlines.of(
            tasks: tasks.requireValue,
            courses: courses.requireValue,
            now: now,
            timeZone: zone.requireValue,
          ),
        ),
      );
    });

/// The next session, ready to show.
class DashboardSession {
  const DashboardSession({
    required this.session,
    required this.task,
    required this.course,
    required this.slot,
    required this.today,
    required this.isRunning,
    required this.conflict,
  });

  final StudySession session;
  final AcademicTask task;
  final Course course;

  /// Its time on the student's own clock.
  final TimeSlot slot;
  final LocalDate today;
  final bool isRunning;

  /// Why it no longer fits the student's data (SF-026), or null.
  final String? conflict;
}

/// What the dashboard shows of the accepted plan.
class DashboardPlan {
  const DashboardPlan({
    required this.next,
    required this.hasPlan,
    required this.needsReplan,
  });

  final DashboardSession? next;
  final bool hasPlan;
  final bool needsReplan;
}

final dashboardPlanProvider = Provider.autoDispose<AsyncValue<DashboardPlan>>((
  ref,
) {
  final view = _plannerView(ref);
  final courses = ref.watch(coursesProvider);
  // Only a badge: the section does not wait for it, or fail with it.
  final conflicts = _guard(() => ref.watch(invalidSessionsProvider)).value;
  final now = ref.watch(dashboardNowProvider);
  return _guard(
    () => combineAccountData([view, courses], () {
      final v = view.requireValue;
      final next = nextStudySession(
        sessions: v.sessions,
        tasks: v.tasks.values,
        courses: courses.requireValue,
        now: now,
      );
      final isRunning = next != null && !next.startAt.isAfter(now);
      return DashboardPlan(
        next: next == null
            ? null
            : DashboardSession(
                session: next,
                task: v.tasks[next.taskId]!,
                course: courses.requireValue.firstWhere(
                  (c) => c.id == next.courseId,
                ),
                slot: TimeSlot(
                  profileWallTime(next.startAt, v.timeZone),
                  profileWallTime(next.endAt, v.timeZone),
                ),
                today: todayIn(now, v.timeZone),
                isRunning: isRunning,
                // The planner does not check a session that has started.
                conflict: isRunning ? null : conflicts?[next.id],
              ),
        hasPlan: v.state.planRevision > 0,
        needsReplan: v.needsReplan,
      );
    }),
  );
});

/// First steps of a new account; the card disappears when all are done.
class DashboardSetup {
  const DashboardSetup({
    required this.hasCourse,
    required this.hasClass,
    required this.hasStudyTime,
    required this.hasTask,
  });

  final bool hasCourse;
  final bool hasClass;
  final bool hasStudyTime;
  final bool hasTask;

  static const stepCount = 4;
  int get doneCount =>
      [hasCourse, hasClass, hasStudyTime, hasTask].where((done) => done).length;
  bool get isDone => doneCount == stepCount;
}

final dashboardSetupProvider = Provider.autoDispose<AsyncValue<DashboardSetup>>(
  (ref) {
    final courses = ref.watch(coursesProvider);
    final classes = ref.watch(visibleClassesProvider);
    final tasks = ref.watch(tasksProvider);
    final planning = ref.watch(planningSetupProvider);
    return combineAccountData(
      [courses, classes, tasks, planning],
      () => DashboardSetup(
        hasCourse: courses.requireValue.isNotEmpty,
        hasClass: classes.requireValue.isNotEmpty,
        hasStudyTime: planning.requireValue.canGeneratePlan,
        hasTask: tasks.requireValue.isNotEmpty,
      ),
    );
  },
);

/// Reads the clock again after the app was in the background.
void refreshDashboardTime(WidgetRef ref) {
  ref.invalidate(dashboardNowProvider);
  ref.invalidate(statisticsNowProvider);
  ref.invalidate(plannerViewProvider);
}

void retryDashboardClasses(WidgetRef ref) {
  ref.invalidate(studentProfileOf);
  ref.invalidate(coursesOf);
  ref.invalidate(timetableClassesOf);
}

void retryDashboardDeadlines(WidgetRef ref) {
  ref.invalidate(studentProfileOf);
  ref.invalidate(coursesOf);
  ref.invalidate(tasksOf);
}

void retryDashboardPlan(WidgetRef ref) {
  retryPlannerView(ref);
  ref.invalidate(coursesOf);
}
