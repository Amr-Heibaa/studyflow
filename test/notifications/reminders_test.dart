import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/notifications/domain/reminders.dart';
import 'package:studyflow/models/models.dart';

import '../models/calendar_fixtures.dart';
import '../models/model_fixtures.dart';

/// Monday 2026-12-07, 10:00 in Cairo (UTC+2).
final _now = DateTime.utc(2026, 12, 7, 8);
const _allOn = NotificationPreferences.allEnabled();

AcademicTask _task({
  String id = 'task-1',
  AcademicTaskType type = AcademicTaskType.assignment,
  DateTime? deadline,
}) => buildAcademicTask(
  id: id,
  taskDeadline: deadline ?? DateTime.utc(2026, 12, 14, 21, 59),
).copyWith(type: type, title: 'Shared models');

StudySession _session({
  String id = 'session-1',
  String taskId = 'task-1',
  DateTime? startAt,
  SessionStatus status = SessionStatus.planned,
}) {
  final start = startAt ?? DateTime.utc(2026, 12, 8, 16);
  return StudySession(
    id: id,
    taskId: taskId,
    courseId: 'course-1',
    startAt: start,
    endAt: start.add(const Duration(minutes: 50)),
    plannedMinutes: 50,
    status: status,
    isPinned: false,
    planRevision: 1,
  );
}

List<Reminder> _build({
  DateTime? now,
  String zone = 'Africa/Cairo',
  NotificationPreferences preferences = _allOn,
  List<Course>? courses,
  List<TimetableClass> classes = const [],
  List<AcademicTask> tasks = const [],
  List<StudySession> sessions = const [],
}) => buildReminders(
  now: now ?? _now,
  timeZoneId: zone,
  preferences: preferences,
  courses: courses ?? [buildCourse()],
  classes: classes,
  tasks: tasks,
  sessions: sessions,
);

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  group('tasks', () {
    test('quizzes and exams are exams, every other type is a deadline', () {
      for (final type in AcademicTaskType.values) {
        final isExam =
            type == AcademicTaskType.quiz || type == AcademicTaskType.exam;
        expect(
          _build(tasks: [_task(type: type)]).single.type,
          isExam ? NotificationType.exam : NotificationType.deadline,
          reason: type.name,
        );
      }
    });

    test('fire at each supported lead time', () {
      final deadline = DateTime.utc(2026, 12, 20, 12);
      for (final minutes in NotificationPreferences.leadMinutesChoices) {
        for (final type in [AcademicTaskType.project, AcademicTaskType.quiz]) {
          final reminder = _build(
            preferences: _allOn.withLeadMinutes(minutes),
            tasks: [_task(type: type, deadline: deadline)],
          ).single;
          expect(
            reminder.fireAt,
            deadline.subtract(Duration(minutes: minutes)),
          );
        }
      }
    });

    test('say what is due and when, in the zone of the student', () {
      final reminder = _build(tasks: [_task()]).single;
      expect(reminder.title, 'Assignment due: Shared models');
      expect(reminder.body, 'TEST-101 · Mon, Dec 14, 23:59');
      expect(
        _build(zone: 'Asia/Tokyo', tasks: [_task()]).single.body,
        'TEST-101 · Tue, Dec 15, 06:59',
      );
      expect(
        _build(tasks: [_task(type: AcademicTaskType.quiz)]).single.title,
        'Upcoming quiz: Shared models',
      );
    });

    test('completed, deleted, overdue and archived ones are left out', () {
      final done = _task().copyWith(
        status: AcademicTaskStatus.completed,
        completedAt: updatedAt,
      );
      expect(_build(tasks: [done]), isEmpty);
      expect(_build(tasks: [_task().copyWith(deletedAt: updatedAt)]), isEmpty);
      expect(_build(tasks: [_task(deadline: _now)]), isEmpty);
      expect(_build(courses: [], tasks: [_task()]), isEmpty);
      expect(
        _build(
          courses: [buildCourse(isArchived: true, archivedAt: updatedAt)],
          tasks: [_task()],
          classes: [buildTimetableClass()],
          sessions: [_session()],
        ),
        isEmpty,
      );
    });

    test('a near deadline keeps its passed reminder time', () {
      final soon = _now.add(const Duration(hours: 2));
      final reminder = _build(tasks: [_task(deadline: soon)]).single;
      expect(reminder.fireAt.isBefore(_now), isTrue);
    });
  });

  group('classes', () {
    test('repeat weekly, 15 minutes before', () {
      // Monday 09:00 has passed at 10:00, so next Monday 08:45.
      final reminder = _build(classes: [buildTimetableClass()]).single;
      expect(reminder.isWeekly, isTrue);
      expect(reminder.fireAt, DateTime.utc(2026, 12, 14, 6, 45));
      expect(reminder.title, 'Lecture: TEST-101');
      expect(reminder.body, 'Mon, 09:00–10:30 · Hall B12');
      expect(
        _build(classes: [buildTimetableClass(location: null)]).single.body,
        'Mon, 09:00–10:30',
      );
    });

    test('later today is today', () {
      final reminder = _build(
        classes: [buildTimetableClass(startMinute: 660, endMinute: 720)],
      ).single;
      expect(reminder.fireAt, DateTime.utc(2026, 12, 7, 8, 45));
    });

    test('just after midnight is reminded the evening before', () {
      final reminder = _build(
        classes: [buildTimetableClass(startMinute: 5, endMinute: 60)],
      ).single;
      // Sunday 23:50 in Cairo.
      expect(reminder.fireAt, DateTime.utc(2026, 12, 13, 21, 50));
    });

    test('keep their local time when the clocks change', () {
      // Cairo moves from UTC+2 to UTC+3 on Friday 2027-04-30.
      DateTime next(DateTime now) =>
          _build(now: now, classes: [buildTimetableClass()]).single.fireAt;
      expect(next(DateTime.utc(2027, 4, 25)), DateTime.utc(2027, 4, 26, 6, 45));
      expect(next(DateTime.utc(2027, 5, 1)), DateTime.utc(2027, 5, 3, 5, 45));
    });

    test('a time that clocks skip moves to the next week', () {
      // 00:00–01:00 does not exist on Friday 2027-04-30 in Cairo.
      final reminder = _build(
        now: DateTime.utc(2027, 4, 28),
        classes: [
          buildTimetableClass(
            dayOfWeek: DateTime.friday,
            startMinute: 45,
            endMinute: 120,
          ),
        ],
      ).single;
      expect(reminder.fireAt, DateTime.utc(2027, 5, 6, 21, 30));
    });

    test('have the same schedule every week, another one in another zone', () {
      final classes = [buildTimetableClass()];
      final first = _build(classes: classes).single;
      final later = _build(
        now: _now.add(const Duration(days: 21)),
        classes: classes,
      ).single;
      expect(later.fireAt, isNot(first.fireAt));
      expect(later.schedule, first.schedule);
      expect(
        _build(zone: 'Asia/Tokyo', classes: classes).single.schedule,
        isNot(first.schedule),
      );
    });
  });

  group('study sessions', () {
    test('are reminded 10 minutes before', () {
      final reminder = _build(
        tasks: [_task()],
        sessions: [_session()],
      ).firstWhere((r) => r.type == NotificationType.studySession);
      expect(reminder.fireAt, DateTime.utc(2026, 12, 8, 15, 50));
      expect(reminder.title, 'Study session: Shared models');
      expect(reminder.body, 'TEST-101 · Tue, Dec 8, 18:00–18:50');
      expect(reminder.isWeekly, isFalse);
    });

    test('are left out when not planned, started or without an open task', () {
      Iterable<Reminder> sessionsOf(
        StudySession session, {
        AcademicTask? task,
      }) => _build(
        tasks: [task ?? _task()],
        sessions: [session],
      ).where((r) => r.type == NotificationType.studySession);

      expect(sessionsOf(_session()), hasLength(1));
      for (final status in SessionStatus.values) {
        if (status == SessionStatus.planned) continue;
        expect(sessionsOf(_session(status: status)), isEmpty);
      }
      expect(sessionsOf(_session(startAt: _now)), isEmpty);
      expect(sessionsOf(_session(taskId: 'gone')), isEmpty);
      expect(
        sessionsOf(
          _session(),
          task: _task().copyWith(
            status: AcademicTaskStatus.completed,
            completedAt: updatedAt,
          ),
        ),
        isEmpty,
      );
    });
  });

  test('a type that is switched off gets no reminder', () {
    List<Reminder> build(NotificationPreferences preferences) => _build(
      preferences: preferences,
      classes: [buildTimetableClass()],
      tasks: [
        _task(),
        _task(id: 'task-2', type: AcademicTaskType.exam),
      ],
      sessions: [_session()],
    );
    const kinds = {
      NotificationType.deadline,
      NotificationType.exam,
      NotificationType.classReminder,
      NotificationType.studySession,
    };
    expect({for (final r in build(_allOn)) r.type}, kinds);
    for (final type in kinds) {
      expect({
        for (final r in build(_allOn.withType(type, enabled: false))) r.type,
      }, kinds.difference({type}));
    }
    // Missed-session alerts belong to SFP-34.
    expect(
      build(_allOn.withType(NotificationType.missedSession, enabled: false)),
      hasLength(4),
    );
  });

  test('are sorted by time with unique keys', () {
    final reminders = _build(
      classes: [buildTimetableClass(id: 'same')],
      tasks: [
        _task(id: 'same'),
        _task(id: 'b', deadline: DateTime.utc(2026, 12, 9)),
      ],
      sessions: [_session(id: 'same', taskId: 'b')],
    );
    expect(reminders.map((r) => r.key).toSet(), hasLength(4));
    for (var i = 1; i < reminders.length; i++) {
      expect(reminders[i].fireAt.isBefore(reminders[i - 1].fireAt), isFalse);
    }
  });
}
