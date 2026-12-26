import 'package:flutter_riverpod/flutter_riverpod.dart';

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
/// SF-024 connects the existing UTC-window seam to the user-scoped repository.
/// Tests can continue to override this provider under its existing contract.
final calendarSessionsProvider = StreamProvider.autoDispose
    .family<List<StudySession>, CalendarSessionWindow>((ref, window) {
      if (ref.watch(currentUidProvider) == null) {
        return Stream.value(const <StudySession>[]);
      }
      return ref
          .watch(plannerRepositoryProvider)
          .watchSessions(from: window.from, to: window.to);
    });

/// Date changes (and their busy periods) for the week starting [weekStart].
final calendarOverridesProvider = StreamProvider.autoDispose
    .family<List<AvailabilityOverride>, LocalDate>(
      (ref, weekStart) => ref
          .watch(availabilityRepositoryProvider)
          .watchOverrides(from: weekStart, until: weekStart.addDays(7)),
    );

/// The seven [CalendarDay]s of the week starting on Monday [weekStart].
///
/// Combines the live course, class, task, session and date-change streams,
/// so any change to them updates the calendar. Loading until every stream has
/// a value; the first error wins.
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

      final sources = <AsyncValue<Object?>>[
        zone,
        courses,
        classes,
        tasks,
        overrides,
        sessions,
      ];
      for (final source in sources) {
        if (source.hasError) {
          return AsyncValue.error(source.error!, source.stackTrace!);
        }
      }
      // Riverpod can retain the previous account's value during reload.
      // Do not combine stale streams (including accepted study sessions)
      // while the current account's dependencies are loading.
      if (sources.any((source) => source.isLoading || !source.hasValue)) {
        return const AsyncValue.loading();
      }
      return AsyncValue.data(
        buildCalendarDays(
          from: weekStart,
          timeZoneId: zone.requireValue,
          now: ref.watch(calendarClockProvider).now(),
          courses: courses.requireValue,
          classes: classes.requireValue,
          tasks: tasks.requireValue,
          sessions: sessions.requireValue,
          overrides: overrides.requireValue,
        ),
      );
    });
