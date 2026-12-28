import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/account_data.dart';
import '../../../models/academic_enums.dart';
import '../../../models/academic_task.dart';
import '../../../models/availability_override.dart';
import '../../../models/local_date.dart';
import '../../../models/study_session.dart';
import '../../auth/data/initial_account_documents.dart';
import '../../auth/providers/auth_providers.dart';
import '../../courses/providers/course_providers.dart';
import '../../planner/providers/planner_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../../tasks/providers/task_providers.dart';
import '../domain/calendar_events.dart';
import 'availability_providers.dart';
import 'timetable_providers.dart';

/// Day list or week grid (S13).
enum CalendarViewMode { day, week }

/// What the calendar is showing. [selected] `null` means "today".
final class CalendarViewState {
  const CalendarViewState({this.mode = CalendarViewMode.day, this.selected});

  final CalendarViewMode mode;
  final LocalDate? selected;
}

/// Calendar view state. Watches [currentUidProvider], so another account
/// starts on today's day view (SF-009 rule).
final calendarViewProvider =
    NotifierProvider<CalendarViewController, CalendarViewState>(
      CalendarViewController.new,
    );

class CalendarViewController extends Notifier<CalendarViewState> {
  @override
  CalendarViewState build() {
    ref.watch(currentUidProvider);
    return const CalendarViewState();
  }

  void setMode(CalendarViewMode mode) =>
      state = CalendarViewState(mode: mode, selected: state.selected);

  /// Selects [date]; [mode] switches the view at the same time.
  void select(LocalDate date, {CalendarViewMode? mode}) =>
      state = CalendarViewState(mode: mode ?? state.mode, selected: date);

  /// Moves the selection by whole weeks from [current].
  void shiftWeeks(LocalDate current, int weeks) => state = CalendarViewState(
    mode: state.mode,
    selected: current.addDays(7 * weeks),
  );

  void showToday() => state = CalendarViewState(mode: state.mode);
}

/// The student's IANA time zone from the profile (D-037). Calendar dates and
/// times are placed in this zone, never the device zone.
final calendarTimeZoneProvider = Provider.autoDispose<AsyncValue<String>>(
  (ref) => ref
      .watch(studentProfileProvider)
      .whenData((profile) => profile?.timeZone ?? defaultStudentTimeZone),
);

/// UTC window used to ask for a week's sessions. One day of margin on each
/// side covers every time-zone offset; [buildCalendarDays] keeps only the
/// sessions that fall on the week's local dates.
typedef CalendarSessionWindow = ({DateTime from, DateTime to});

CalendarSessionWindow sessionWindowFor(LocalDate weekStart) {
  final start = DateTime.utc(weekStart.year, weekStart.month, weekStart.day);
  return (
    from: start.subtract(const Duration(days: 1)),
    to: start.add(const Duration(days: 8)),
  );
}

/// Accepted study sessions shown on the calendar.
///
/// SF-024: the UTC-window facade shares the account-keyed planner stream.
/// Retry invalidates studySessionsOf (D-044).
final calendarSessionsProvider = Provider.autoDispose
    .family<AsyncValue<List<StudySession>>, CalendarSessionWindow>((
      ref,
      window,
    ) {
      if (ref.watch(currentUidProvider) == null) {
        return const AsyncData(<StudySession>[]);
      }
      return ref.watch(studySessionsProvider(window));
    });

/// Date changes (and their busy periods) for the week starting [weekStart].
final calendarOverridesProvider = Provider.autoDispose
    .family<AsyncValue<List<AvailabilityOverride>>, LocalDate>(
      (ref, weekStart) => watchAccountOverrides(
        ref,
        from: weekStart,
        until: weekStart.addDays(7),
      ),
    );

/// The seven [CalendarDay]s of the week starting on Saturday [weekStart].
///
/// Combines the live course, class, task, session and date-change streams,
/// so any change to them updates the calendar, and reads the clock again when
/// the next session is missed or the next task is overdue. Loading until every
/// stream has a value; the first error wins.
final calendarWeekProvider = Provider.autoDispose
    .family<AsyncValue<List<CalendarDay>>, LocalDate>((ref, weekStart) {
      final zone = ref.watch(calendarTimeZoneProvider);
      final courses = ref.watch(coursesProvider);
      final classes = ref.watch(visibleClassesProvider);
      final tasks = ref.watch(tasksProvider);
      final overrides = ref.watch(calendarOverridesProvider(weekStart));
      final sessions = ref.watch(
        calendarSessionsProvider(sessionWindowFor(weekStart)),
      );
      final now = ref.watch(calendarClockProvider).now();
      final next = [
        for (final s in sessions.value ?? const <StudySession>[])
          if (s.status == SessionStatus.planned && s.endAt.isAfter(now))
            s.endAt,
        // Not yet overdue at the deadline itself (D-025).
        for (final t in tasks.value ?? const <AcademicTask>[])
          if (t.status != AcademicTaskStatus.completed &&
              !t.deadline.isBefore(now))
            t.deadline.add(const Duration(milliseconds: 1)),
      ].fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
      if (next != null) {
        final timer = Timer(next.difference(now), ref.invalidateSelf);
        ref.onDispose(timer.cancel);
      }

      final sources = <AsyncValue<Object?>>[
        zone,
        courses,
        classes,
        tasks,
        overrides,
        sessions,
      ];
      return combineAccountData(
        sources,
        () => buildCalendarDays(
          from: weekStart,
          timeZoneId: zone.requireValue,
          now: now,
          courses: courses.requireValue,
          classes: classes.requireValue,
          tasks: tasks.requireValue,
          sessions: sessions.requireValue,
          overrides: overrides.requireValue,
        ),
      );
    });
