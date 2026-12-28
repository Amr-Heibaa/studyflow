import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/account_data.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/time_zone_converter.dart';
import '../../../models/academic_enums.dart';
import '../../../models/academic_task.dart';
import '../../auth/providers/auth_providers.dart';
import '../../calendar/providers/calendar_providers.dart';
import '../../courses/providers/course_providers.dart';
import '../../planner/providers/planner_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../../study_tracking/providers/study_tracking_providers.dart';
import '../../tasks/providers/task_providers.dart';
import '../domain/study_statistics.dart';

final statisticsClockProvider = Provider<Clock>((ref) => const SystemClock());

/// One shared event-driven clock for the observed statistics queries. Refresh
/// at the next profile-local midnight or strictly after a pending deadline,
/// rather than recalculating every second. Source changes reschedule the event;
/// resume explicitly invalidates this provider. No new repository reads.
final statisticsNowProvider = Provider.autoDispose<DateTime>((ref) {
  final clock = ref.watch(statisticsClockProvider);
  final now = clock.now().toUtc();
  if (ref.watch(currentUidProvider) == null) return now;
  final zone = ref.watch(calendarTimeZoneProvider);
  final tasks = ref.watch(tasksProvider);
  DateTime? next;
  if (zone.hasValue) {
    try {
      next = StatisticsWindow.at(
        now,
        zone.requireValue,
        StatisticsPeriod.last7Days,
      ).to;
    } on InvalidTimeZoneException {
      // The statistics provider reports the invalid zone as an error. A
      // profile update will rebuild this clock and calculate a new boundary.
    }
  }
  for (final task in tasks.value ?? const <AcademicTask>[]) {
    if (task.isDeleted ||
        task.status == AcademicTaskStatus.completed ||
        task.deadline.isBefore(now)) {
      continue;
    }
    // D-025 is strictly after the deadline; timers have millisecond precision.
    final event = task.deadline.add(const Duration(milliseconds: 1));
    if (next == null || event.isBefore(next)) next = event;
  }
  if (next != null) {
    final timer = Timer(next.difference(now), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  return now;
});

/// Public S23 and SFP-37 read contract; only existing owner-keyed sources.
final studyStatisticsProvider = Provider.autoDispose
    .family<AsyncValue<StudyStatistics>, StatisticsQuery>((ref, query) {
      if (ref.watch(currentUidProvider) == null) {
        return AsyncError(
          StateError('Sign in to view statistics.'),
          StackTrace.current,
        );
      }
      final zone = ref.watch(calendarTimeZoneProvider);
      final courses = ref.watch(taskCoursesProvider);
      final tasks = ref.watch(tasksProvider);
      final logs = ref.watch(studyLogsProvider);
      final now = ref.watch(statisticsNowProvider);
      try {
        if (!zone.hasValue || (zone.hasError && !zone.isLoading)) {
          // The session window needs a usable zone first. Still combine the
          // other sources so their final errors keep the D-044 precedence.
          return combineAccountData([
            zone,
            courses,
            tasks,
            logs,
          ], () => throw StateError('Time zone unavailable.'));
        }
        final window = StatisticsWindow.at(
          now,
          zone.requireValue,
          query.period,
        );
        final sessions = ref.watch(
          studySessionsProvider((from: window.from, to: window.to)),
        );
        return combineAccountData(
          [zone, courses, tasks, logs, sessions],
          () => StudyStatistics.calculate(
            courses: courses.requireValue,
            tasks: tasks.requireValue,
            logs: logs.requireValue,
            sessions: sessions.requireValue,
            courseId: query.courseId,
            window: window,
            now: now,
          ),
        );
      } catch (error, stack) {
        return AsyncError(error, stack);
      }
    });

void retryStudyStatistics(WidgetRef ref) {
  ref.invalidate(studentProfileOf);
  ref.invalidate(allCoursesOf);
  ref.invalidate(tasksOf);
  ref.invalidate(studyLogsOf);
  ref.invalidate(studySessionsOf);
}
