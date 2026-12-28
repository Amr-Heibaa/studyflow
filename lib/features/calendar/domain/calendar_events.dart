/// Pure rules for the daily and weekly academic calendar (S13, SF-016).
///
/// Builds what the calendar shows for each local date from the existing
/// streams (classes, tasks, planner sessions, availability date changes). It
/// keeps references to the source records instead of copying them, so there is
/// no second store of event data. No Flutter or Firebase imports.
library;

import '../../../core/utils/time_zone_converter.dart';
import '../../../models/academic_enums.dart';
import '../../../models/academic_task.dart';
import '../../../models/availability_override.dart';
import '../../../models/calendar_validation.dart';
import '../../../models/course.dart';
import '../../../models/local_date.dart';
import '../../../models/study_session.dart';
import '../../../models/timetable_class.dart';
import 'timetable.dart';

/// What a calendar entry is.
enum CalendarEventKind { academicClass, studySession, busy, deadline }

/// Extra state shown on deadlines and study sessions.
enum CalendarEventState { normal, completed, overdue, missed }

/// One entry on one local date. [startMinute]/[endMinute] are wall-clock
/// minutes in the student's time zone (`endMinute` 1440 = midnight). A
/// deadline is a point in time, so its start and end are equal.
final class CalendarEvent {
  const CalendarEvent._({
    required this.kind,
    required this.date,
    required this.startMinute,
    required this.endMinute,
    this.state = CalendarEventState.normal,
    this.course,
    this.timetableClass,
    this.task,
    this.session,
    this.override,
  });

  final CalendarEventKind kind;
  final LocalDate date;
  final int startMinute;
  final int endMinute;
  final CalendarEventState state;

  /// The course of a class, deadline or session (null for a busy period).
  final Course? course;

  /// Set for [CalendarEventKind.academicClass].
  final TimetableClass? timetableClass;

  /// Set for a deadline; also set for a session when its task is still listed.
  final AcademicTask? task;

  /// Set for [CalendarEventKind.studySession].
  final StudySession? session;

  /// Set for [CalendarEventKind.busy]: the date change the period belongs to.
  final AvailabilityOverride? override;

  /// Stable ID of the source record, used to order equal-time entries.
  String get sourceId => switch (kind) {
    CalendarEventKind.academicClass => timetableClass!.id,
    CalendarEventKind.studySession => session!.id,
    CalendarEventKind.deadline => task!.id,
    CalendarEventKind.busy => '${date.toIsoString()}@$startMinute',
  };
}

/// Everything the calendar shows for one local date.
final class CalendarDay {
  const CalendarDay({
    required this.date,
    required this.events,
    required this.override,
  });

  final LocalDate date;

  /// In time order; see [compareCalendarEvents].
  final List<CalendarEvent> events;

  /// The availability date change for this date, if there is one.
  final AvailabilityOverride? override;

  /// The student marked this date "Not available" (`availableSlots == []`).
  bool get isUnavailableAllDay => override?.availableSlots?.isEmpty ?? false;

  /// The date uses different study times than the usual week.
  bool get hasDifferentTimes => override?.availableSlots?.isNotEmpty ?? false;
}

/// Saturday of the week that contains [date].
LocalDate weekStartOf(LocalDate date) =>
    date.addDays(-weekDays.indexOf(date.isoWeekday));

/// The student's current local date in [timeZoneId].
LocalDate todayIn(DateTime now, String timeZoneId) =>
    LocalDate.fromDateTime(TimeZoneConverter.utcToLocal(now, timeZoneId));

/// "09:05" for 545. 1440 reads "24:00".
String formatClock(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:'
    '${(minute % 60).toString().padLeft(2, '0')}';

const _monthShortNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "Dec 7".
String shortDateLabel(LocalDate date) =>
    '${_monthShortNames[date.month - 1]} ${date.day}';

/// Orders entries by start time, then classes, sessions, busy periods and
/// deadlines, then by source ID so the order never changes between rebuilds.
int compareCalendarEvents(CalendarEvent a, CalendarEvent b) {
  final byStart = a.startMinute.compareTo(b.startMinute);
  if (byStart != 0) return byStart;
  final byKind = a.kind.index.compareTo(b.kind.index);
  if (byKind != 0) return byKind;
  return a.sourceId.compareTo(b.sourceId);
}

/// Builds [dayCount] consecutive [CalendarDay]s starting at [from].
///
/// * Classes recur on their local ISO weekday ([classesOn]).
/// * Deadlines and sessions are UTC instants placed on the student's local
///   date and time in [timeZoneId], never the device zone.
/// * Courses not in [courses] (archived or unknown) are hidden with their
///   classes, deadlines and sessions. Deleted tasks and cancelled sessions are
///   not shown.
/// * A date change's busy periods become [CalendarEventKind.busy] entries.
/// * A session that runs past midnight is shown until midnight of its start
///   date.
List<CalendarDay> buildCalendarDays({
  required LocalDate from,
  int dayCount = 7,
  required String timeZoneId,
  required DateTime now,
  required Iterable<Course> courses,
  required Iterable<TimetableClass> classes,
  required Iterable<AcademicTask> tasks,
  required Iterable<StudySession> sessions,
  required Iterable<AvailabilityOverride> overrides,
}) {
  final until = from.addDays(dayCount);
  bool inRange(LocalDate date) => !date.isBefore(from) && date.isBefore(until);

  final courseById = {
    for (final course in courses)
      if (!course.isArchived) course.id: course,
  };
  final taskById = {for (final task in tasks) task.id: task};
  final byDate = <LocalDate, List<CalendarEvent>>{
    for (var i = 0; i < dayCount; i++) from.addDays(i): <CalendarEvent>[],
  };
  final overrideByDate = <LocalDate, AvailabilityOverride>{
    for (final override in overrides)
      if (inRange(override.localDate)) override.localDate: override,
  };

  final visibleClasses = [
    for (final c in classes)
      if (courseById.containsKey(c.courseId)) c,
  ];
  for (final date in byDate.keys) {
    for (final c in classesOn(date, visibleClasses)) {
      byDate[date]!.add(
        CalendarEvent._(
          kind: CalendarEventKind.academicClass,
          date: date,
          startMinute: c.startMinute,
          endMinute: c.endMinute,
          course: courseById[c.courseId],
          timetableClass: c,
        ),
      );
    }
  }

  for (final task in tasks) {
    final course = courseById[task.courseId];
    if (task.isDeleted || course == null) continue;
    final at = _place(task.deadline, timeZoneId);
    if (!inRange(at.date)) continue;
    byDate[at.date]!.add(
      CalendarEvent._(
        kind: CalendarEventKind.deadline,
        date: at.date,
        startMinute: at.minute,
        endMinute: at.minute,
        state: task.status == AcademicTaskStatus.completed
            ? CalendarEventState.completed
            : task.isOverdueAt(now)
            ? CalendarEventState.overdue
            : CalendarEventState.normal,
        course: course,
        task: task,
      ),
    );
  }

  for (final session in sessions) {
    final course = courseById[session.courseId];
    if (session.status == SessionStatus.cancelled || course == null) continue;
    final start = _place(session.startAt, timeZoneId);
    if (!inRange(start.date)) continue;
    final end = _place(session.endAt, timeZoneId);
    final endMinute = end.date == start.date ? end.minute : minutesPerDay;
    byDate[start.date]!.add(
      CalendarEvent._(
        kind: CalendarEventKind.studySession,
        date: start.date,
        startMinute: start.minute,
        endMinute: endMinute,
        state: switch (session.status) {
          SessionStatus.completed => CalendarEventState.completed,
          SessionStatus.missed => CalendarEventState.missed,
          _ when !session.endAt.isAfter(now) => CalendarEventState.missed,
          _ => CalendarEventState.normal,
        },
        course: course,
        task: taskById[session.taskId],
        session: session,
      ),
    );
  }

  for (final override in overrideByDate.values) {
    for (final busy in override.blockedSlots) {
      byDate[override.localDate]!.add(
        CalendarEvent._(
          kind: CalendarEventKind.busy,
          date: override.localDate,
          startMinute: busy.startMinute,
          endMinute: busy.endMinute,
          override: override,
        ),
      );
    }
  }

  return [
    for (final MapEntry(key: date, value: events) in byDate.entries)
      CalendarDay(
        date: date,
        events: List.unmodifiable(events..sort(compareCalendarEvents)),
        override: overrideByDate[date],
      ),
  ];
}

({LocalDate date, int minute}) _place(DateTime instant, String timeZoneId) {
  final local = TimeZoneConverter.utcToLocal(instant, timeZoneId);
  return (
    date: LocalDate.fromDateTime(local),
    minute: local.hour * 60 + local.minute,
  );
}
