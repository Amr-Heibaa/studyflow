/// Pure rules for the Home dashboard (S05, SF-033, D-054).
///
/// They pick and order what the dashboard lists from the existing streams.
/// Totals and rates come from `StudyStatistics` (D-052), never from here. No
/// Flutter or Firebase imports.
library;

import '../../../core/utils/time_zone_converter.dart';
import '../../../models/models.dart';
import '../../calendar/domain/calendar_events.dart' show todayIn;
import '../../calendar/domain/timetable.dart' show classesOn;
import '../../planner/data/planner_profile_time.dart'
    show profileDayBoundary, profileInstant, profileWallTime;

const _noon = 12;
const _evening = 18;

/// "Good morning" until noon, "Good afternoon" until 18:00.
String greetingAt(int hour) => hour < _noon
    ? 'Good morning'
    : hour < _evening
    ? 'Good afternoon'
    : 'Good evening';

/// [due] is the deadline in wall-clock fields of the student's zone.
typedef CourseTask = ({AcademicTask task, Course course, DateTime due});
typedef CourseClass = ({TimetableClass timetableClass, Course course});

/// Active courses by ID. Archived ones are hidden from the dashboard's lists,
/// as on the calendar and in the planner; statistics still count them.
Map<String, Course> _active(Iterable<Course> courses) => {
  for (final course in courses)
    if (!course.isArchived) course.id: course,
};

/// Open tasks of active courses, split by D-025.
final class DashboardDeadlines {
  const DashboardDeadlines._({
    required this.today,
    required this.overdue,
    required this.upcoming,
    required this.dueToday,
  });

  factory DashboardDeadlines.of({
    required Iterable<AcademicTask> tasks,
    required Iterable<Course> courses,
    required DateTime now,
    required String timeZone,
  }) {
    final active = _active(courses);
    final open =
        <CourseTask>[
          for (final task in tasks)
            if (!task.isDeleted && task.status != AcademicTaskStatus.completed)
              if (active[task.courseId] case final course?)
                (
                  task: task,
                  course: course,
                  due: profileWallTime(task.deadline, timeZone),
                ),
        ]..sort((a, b) {
          final byDeadline = a.task.deadline.compareTo(b.task.deadline);
          return byDeadline != 0 ? byDeadline : a.task.id.compareTo(b.task.id);
        });
    final today = todayIn(now, timeZone);
    final upcoming = [
      for (final item in open)
        if (!item.task.isOverdueAt(now)) item,
    ];
    return DashboardDeadlines._(
      today: today,
      overdue: [
        for (final item in open)
          if (item.task.isOverdueAt(now)) item,
      ],
      upcoming: upcoming,
      dueToday: upcoming
          .where((item) => LocalDate.fromDateTime(item.due) == today)
          .length,
    );
  }

  /// The student's local date.
  final LocalDate today;

  /// Oldest deadline first.
  final List<CourseTask> overdue;

  /// Nearest deadline first.
  final List<CourseTask> upcoming;

  /// How many of [upcoming] are due on the student's local today.
  final int dueToday;
}

/// Today's classes of active courses.
final class DashboardClasses {
  const DashboardClasses._({required this.today, required this.hasTimetable});

  factory DashboardClasses.of({
    required Iterable<TimetableClass> classes,
    required Iterable<Course> courses,
    required DateTime now,
    required String timeZone,
  }) {
    final active = _active(courses);
    final visible = classes.where((c) => active.containsKey(c.courseId));
    return DashboardClasses._(
      today: [
        for (final c in classesOn(todayIn(now, timeZone), visible))
          (timetableClass: c, course: active[c.courseId]!),
      ],
      hasTimetable: visible.isNotEmpty,
    );
  }

  /// In time order.
  final List<CourseClass> today;

  /// Whether there is a class on any day.
  final bool hasTimetable;
}

/// The earliest planned session that has not ended and still has work to do:
/// its task exists and is not completed, and its course is active.
StudySession? nextStudySession({
  required Iterable<StudySession> sessions,
  required Iterable<AcademicTask> tasks,
  required Iterable<Course> courses,
  required DateTime now,
}) {
  final active = _active(courses);
  final open = {
    for (final task in tasks)
      if (!task.isDeleted && task.status != AcademicTaskStatus.completed)
        task.id,
  };
  StudySession? next;
  for (final s in sessions) {
    if (s.status != SessionStatus.planned ||
        !s.endAt.isAfter(now) ||
        !open.contains(s.taskId) ||
        !active.containsKey(s.courseId)) {
      continue;
    }
    if (next == null || s.startAt.isBefore(next.startAt)) next = s;
  }
  return next;
}

/// The next instant at which the dashboard shows something else although no
/// data changed: noon, 18:00 or midnight on the student's clock, just after a
/// deadline (D-025), or the start or end of a planned session.
DateTime? nextDashboardRefresh({
  required DateTime now,
  required String? timeZone,
  required Iterable<AcademicTask> tasks,
  required Iterable<StudySession> sessions,
}) {
  final candidates = <DateTime>[
    if (timeZone != null) ..._clockBoundaries(now, timeZone),
    for (final task in tasks)
      if (!task.isDeleted && task.status != AcademicTaskStatus.completed)
        // Strictly after the deadline; timers have millisecond precision.
        task.deadline.add(const Duration(milliseconds: 1)),
    for (final s in sessions)
      if (s.status == SessionStatus.planned) ...[s.startAt, s.endAt],
  ].where((instant) => instant.isAfter(now));
  return candidates.isEmpty
      ? null
      : candidates.reduce((a, b) => b.isBefore(a) ? b : a);
}

List<DateTime> _clockBoundaries(DateTime now, String timeZone) {
  final instants = <DateTime>[];
  void add(DateTime Function() resolve) {
    try {
      instants.add(resolve());
    } on TimeZoneConversionException {
      // An unknown zone, or an hour a clock change removes or repeats. The
      // sections report an unusable zone themselves.
    }
  }

  final LocalDate today;
  try {
    today = todayIn(now, timeZone);
  } on TimeZoneConversionException {
    return instants;
  }
  for (final hour in [_noon, _evening]) {
    add(
      () => profileInstant(
        DateTime.utc(today.year, today.month, today.day, hour),
        timeZone,
      ),
    );
  }
  add(() => profileDayBoundary(today.addDays(1), timeZone));
  return instants;
}
