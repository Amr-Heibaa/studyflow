/// Pure rules for which reminders a student gets, and when (SF-029, D-049).
///
/// Reads the same records as the calendar and stores nothing. No Flutter or
/// Firebase imports.
library;

import '../../../core/utils/time_zone_converter.dart';
import '../../../models/academic_enums.dart';
import '../../../models/academic_task.dart';
import '../../../models/calendar_enums.dart';
import '../../../models/calendar_validation.dart';
import '../../../models/course.dart';
import '../../../models/local_date.dart';
import '../../../models/study_session.dart';
import '../../../models/timetable_class.dart';
import '../../../models/user_settings.dart';
import '../../calendar/domain/calendar_events.dart';
import '../../calendar/domain/timetable.dart';

/// Minutes before a class starts (D-049).
const classReminderMinutes = 15;

/// Minutes before a planned study session starts (D-049).
const sessionReminderMinutes = 10;

/// One reminder of a task, class or study session.
final class Reminder {
  const Reminder({
    required this.type,
    required this.sourceId,
    required this.fireAt,
    required this.timeZoneId,
    required this.title,
    required this.body,
    this.isWeekly = false,
  });

  final NotificationType type;

  /// ID of the task, class or session.
  final String sourceId;

  /// UTC instant. It can be in the past while the event itself is still
  /// ahead (a deadline in 2 hours, reminded 1 day before): such a reminder is
  /// not scheduled, but one that is already shown may stay.
  final DateTime fireAt;

  /// The student's zone: [isWeekly] repeats at the same local time in it.
  final String timeZoneId;
  final String title;
  final String body;
  final bool isWeekly;

  /// Unique among one student's reminders and stable while the source exists.
  String get key => '${type.name}/$sourceId';

  /// Changes exactly when the reminder has to be set at another time. A
  /// weekly one stays the same from week to week.
  String get schedule {
    if (!isWeekly) return fireAt.toIso8601String();
    final local = TimeZoneConverter.utcToLocal(fireAt, timeZoneId);
    return '$timeZoneId ${local.weekday} ${formatClock(_minuteOf(local))}';
  }
}

/// One student's reminders.
final class ReminderPlan {
  const ReminderPlan({required this.uid, required this.reminders});

  final String uid;
  final List<Reminder> reminders;
}

/// The reminders of everything that is still ahead at [now], soonest first.
///
/// * Archived or unknown courses are left out with their tasks, classes and
///   sessions, as in the calendar.
/// * Completed or deleted tasks, sessions that are not planned any more or
///   whose task is finished, and types switched off get no reminder.
/// * Quizzes count as exams.
/// * All times shown are in [timeZoneId], never in the device's zone.
List<Reminder> buildReminders({
  required DateTime now,
  required String timeZoneId,
  required NotificationPreferences preferences,
  required Iterable<Course> courses,
  required Iterable<TimetableClass> classes,
  required Iterable<AcademicTask> tasks,
  required Iterable<StudySession> sessions,
}) {
  final courseById = {
    for (final course in courses)
      if (!course.isArchived) course.id: course,
  };
  final openTasks = {
    for (final task in tasks)
      if (!task.isDeleted && task.status != AcademicTaskStatus.completed)
        task.id: task,
  };
  DateTime local(DateTime instant) =>
      TimeZoneConverter.utcToLocal(instant, timeZoneId);
  String clock(DateTime instant) => formatClock(_minuteOf(local(instant)));
  // Every text names its day: after a restart, Android shows a reminder that
  // was due while the phone was off, even days later.
  String day(DateTime instant) {
    final date = LocalDate.fromDateTime(local(instant));
    return '${isoWeekdayShortNames[date.isoWeekday]}, ${shortDateLabel(date)}';
  }

  final reminders = <Reminder>[];
  for (final task in openTasks.values) {
    final course = courseById[task.courseId];
    final type = switch (task.type) {
      AcademicTaskType.exam || AcademicTaskType.quiz => NotificationType.exam,
      _ => NotificationType.deadline,
    };
    if (course == null ||
        !preferences.isEnabled(type) ||
        !task.deadline.isAfter(now)) {
      continue;
    }
    reminders.add(
      Reminder(
        type: type,
        sourceId: task.id,
        fireAt: task.deadline.toUtc().subtract(
          Duration(minutes: preferences.leadMinutes(type)),
        ),
        timeZoneId: timeZoneId,
        title: '${_taskHeading(task.type)}: ${task.title}',
        body:
            '${courseLabel(course)} · '
            '${day(task.deadline)}, ${clock(task.deadline)}',
      ),
    );
  }

  if (preferences.isEnabled(NotificationType.classReminder)) {
    for (final timetableClass in classes) {
      final course = courseById[timetableClass.courseId];
      final fireAt = course == null
          ? null
          : _nextClassReminder(timetableClass, now, timeZoneId);
      if (fireAt == null) continue;
      reminders.add(
        Reminder(
          type: NotificationType.classReminder,
          sourceId: timetableClass.id,
          fireAt: fireAt,
          timeZoneId: timeZoneId,
          isWeekly: true,
          title:
              '${classTypeLabel(timetableClass.type)}: '
              '${courseLabel(course!)}',
          body: [
            '${isoWeekdayShortNames[timetableClass.dayOfWeek]}, '
                '${formatClock(timetableClass.startMinute)}–'
                '${formatClock(timetableClass.endMinute)}',
            ?timetableClass.location,
          ].join(' · '),
        ),
      );
    }
  }

  if (preferences.isEnabled(NotificationType.studySession)) {
    for (final session in sessions) {
      final course = courseById[session.courseId];
      final task = openTasks[session.taskId];
      if (course == null ||
          task == null ||
          session.status != SessionStatus.planned ||
          !session.startAt.isAfter(now)) {
        continue;
      }
      reminders.add(
        Reminder(
          type: NotificationType.studySession,
          sourceId: session.id,
          fireAt: session.startAt.toUtc().subtract(
            const Duration(minutes: sessionReminderMinutes),
          ),
          timeZoneId: timeZoneId,
          title: 'Study session: ${task.title}',
          body:
              '${courseLabel(course)} · ${day(session.startAt)}, '
              '${clock(session.startAt)}–${clock(session.endAt)}',
        ),
      );
    }
  }

  return reminders..sort((a, b) {
    final byTime = a.fireAt.compareTo(b.fireAt);
    return byTime != 0 ? byTime : a.key.compareTo(b.key);
  });
}

String _taskHeading(AcademicTaskType type) => switch (type) {
  AcademicTaskType.assignment => 'Assignment due',
  AcademicTaskType.project => 'Project due',
  AcademicTaskType.revision => 'Revision due',
  AcademicTaskType.other => 'Task due',
  AcademicTaskType.quiz => 'Upcoming quiz',
  AcademicTaskType.exam => 'Upcoming exam',
};

int _minuteOf(DateTime local) => local.hour * 60 + local.minute;

/// The first reminder of [timetableClass] after [now]. A class just after
/// midnight is reminded late on the day before.
DateTime? _nextClassReminder(
  TimetableClass timetableClass,
  DateTime now,
  String timeZoneId,
) {
  var minute = timetableClass.startMinute - classReminderMinutes;
  var weekday = timetableClass.dayOfWeek;
  if (minute < 0) {
    minute += minutesPerDay;
    weekday = weekday == DateTime.monday ? DateTime.sunday : weekday - 1;
  }
  final today = todayIn(now, timeZoneId);
  // Two weeks: next week's time may not exist because of a clock change. The
  // phone repeats the local time itself and uses the shifted time that week.
  for (var i = 0; i <= 14; i++) {
    final date = today.addDays(i);
    if (date.isoWeekday != weekday) continue;
    final at = _instant(date, minute, timeZoneId);
    if (at != null && at.isAfter(now)) return at;
  }
  return null;
}

/// Null when clocks skip this local time; the first of the two instants when
/// they repeat it.
DateTime? _instant(LocalDate date, int minute, String timeZoneId) {
  try {
    return TimeZoneConverter.localToUtc(
      timeZoneId: timeZoneId,
      year: date.year,
      month: date.month,
      day: date.day,
      hour: minute ~/ 60,
      minute: minute % 60,
    );
  } on AmbiguousLocalTimeException catch (error) {
    return error.candidateInstants.first;
  } on NonexistentLocalTimeException {
    return null;
  }
}
