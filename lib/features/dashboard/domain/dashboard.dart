/// The rules behind the Home screen.
library;

import '../../../core/utils/time_zone_converter.dart';
import '../../../models/models.dart';
import '../../calendar/domain/calendar_events.dart' show todayIn;
import '../../calendar/domain/timetable.dart' show classesOn;
import '../../planner/data/planner_profile_time.dart'
    show profileDayBoundary, profileInstant, profileWallTime;

const _noon = 12;
const _evening = 18;

/// Picks the greeting for the hour.
String greetingAt(int hour) => hour < _noon
    ? 'Good morning'
    : hour < _evening
    ? 'Good afternoon'
    : 'Good evening';

/// A task with its course and deadline.
typedef CourseTask = ({AcademicTask task, Course course, DateTime due});

/// A class with its course.
typedef CourseClass = ({TimetableClass timetableClass, Course course});

/// Keeps only the active courses.
Map<String, Course> _active(Iterable<Course> courses) => {
  for (final course in courses)
    if (!course.isArchived) course.id: course,
};

/// Open tasks, split into overdue and upcoming.
final class DashboardDeadlines {
  const DashboardDeadlines._({
    required this.today,
    required this.overdue,
    required this.upcoming,
    required this.dueToday,
  });

  /// Sorts the open tasks by deadline.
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

  final LocalDate today;

  final List<CourseTask> overdue;

  final List<CourseTask> upcoming;

  final int dueToday;
}

/// Today's classes.
final class DashboardClasses {
  const DashboardClasses._({required this.today, required this.hasTimetable});

  /// Finds today's classes in the timetable.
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

  final List<CourseClass> today;

  final bool hasTimetable;
}

/// Finds the next planned study session.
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

/// Finds when Home needs to update next.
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
        task.deadline.add(const Duration(milliseconds: 1)),
    for (final s in sessions)
      if (s.status == SessionStatus.planned) ...[s.startAt, s.endAt],
  ].where((instant) => instant.isAfter(now));
  return candidates.isEmpty
      ? null
      : candidates.reduce((a, b) => b.isBefore(a) ? b : a);
}

/// Lists the times when the greeting or date changes.
List<DateTime> _clockBoundaries(DateTime now, String timeZone) {
  final instants = <DateTime>[];
  void add(DateTime Function() resolve) {
    try {
      instants.add(resolve());
    } on TimeZoneConversionException {
      // Skip a time that cannot be worked out.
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
