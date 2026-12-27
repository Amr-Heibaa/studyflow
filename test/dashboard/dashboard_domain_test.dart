import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/dashboard/domain/dashboard.dart';
import 'package:studyflow/models/models.dart';

import '../models/calendar_fixtures.dart';
import '../models/model_fixtures.dart';

const _cairo = 'Africa/Cairo'; // UTC+2 in December.

/// Thursday 2026-12-10, 12:00 in Cairo.
final _now = DateTime.utc(2026, 12, 10, 10);

StudySession _session(
  String id, {
  required DateTime start,
  String taskId = 'task-1',
  String courseId = 'course-1',
  SessionStatus status = SessionStatus.planned,
}) => StudySession(
  id: id,
  taskId: taskId,
  courseId: courseId,
  startAt: start,
  endAt: start.add(const Duration(minutes: 50)),
  plannedMinutes: 50,
  status: status,
  isPinned: false,
  planRevision: 1,
);

DashboardDeadlines _deadlines(
  List<AcademicTask> tasks, {
  List<Course>? courses,
  DateTime? now,
  String zone = _cairo,
}) => DashboardDeadlines.of(
  tasks: tasks,
  courses: courses ?? [buildCourse()],
  now: now ?? _now,
  timeZone: zone,
);

List<String> _ids(Iterable<CourseTask> items) => [
  for (final item in items) item.task.id,
];

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  group('greetingAt', () {
    test('changes at noon and 18:00', () {
      expect(
        [
          for (final hour in [0, 11, 12, 17, 18, 23]) greetingAt(hour),
        ],
        [
          'Good morning',
          'Good morning',
          'Good afternoon',
          'Good afternoon',
          'Good evening',
          'Good evening',
        ],
      );
    });
  });

  group('deadlines', () {
    test('a task due exactly now is upcoming, one just past is overdue', () {
      final result = _deadlines([
        buildAcademicTask(id: 'exact', taskDeadline: _now),
        buildAcademicTask(
          id: 'past',
          taskDeadline: _now.subtract(const Duration(milliseconds: 1)),
        ),
      ]);
      expect(_ids(result.overdue), ['past']);
      expect(_ids(result.upcoming), ['exact']);
    });

    test('completed and deleted tasks are never listed', () {
      final past = _now.subtract(const Duration(days: 1));
      final result = _deadlines([
        for (final due in [past, _now.add(const Duration(days: 1))]) ...[
          buildAcademicTask(
            id: 'done-$due',
            taskDeadline: due,
            status: AcademicTaskStatus.completed,
            completedAt: _now,
          ).copyWith(remainingMinutes: 0),
          buildAcademicTask(
            id: 'deleted-$due',
            taskDeadline: due,
            deletedAt: _now,
          ),
        ],
      ]);
      expect(result.overdue, isEmpty);
      expect(result.upcoming, isEmpty);
    });

    test('tasks of archived or unknown courses are not listed', () {
      final archived = buildCourse(
        id: 'old',
        isArchived: true,
        archivedAt: _now,
      );
      final result = _deadlines(
        [
          buildAcademicTask(id: 'archived').copyWith(courseId: 'old'),
          buildAcademicTask(id: 'unknown').copyWith(courseId: 'nowhere'),
          buildAcademicTask(id: 'active'),
        ],
        courses: [buildCourse(), archived],
      );
      expect(_ids(result.upcoming), ['active']);
      expect(result.upcoming.single.course.id, 'course-1');
    });

    test('both lists start with the earliest deadline, then the ID', () {
      AcademicTask due(String id, int hours) => buildAcademicTask(
        id: id,
        taskDeadline: _now.add(Duration(hours: hours)),
      );
      final result = _deadlines([
        due('d', 5),
        due('c', 2),
        due('b', 2),
        due('y', -1),
        due('x', -9),
      ]);
      expect(_ids(result.upcoming), ['b', 'c', 'd']);
      expect(_ids(result.overdue), ['x', 'y']);
    });

    test('due today follows the profile zone, not UTC', () {
      // 22:30 UTC on Dec 10 is Dec 11 in Cairo but still Dec 10 in London.
      final tasks = [
        buildAcademicTask(taskDeadline: DateTime.utc(2026, 12, 10, 22, 30)),
      ];
      expect(_deadlines(tasks).dueToday, 0);
      expect(_deadlines(tasks, zone: 'Europe/London').dueToday, 1);
    });
  });

  group('classes today', () {
    final thursday = buildTimetableClass(
      id: 'late',
      dayOfWeek: DateTime.thursday,
      startMinute: 780,
      endMinute: 840,
    );
    final early = buildTimetableClass(
      id: 'early',
      dayOfWeek: DateTime.thursday,
    );
    final friday = buildTimetableClass(id: 'fri', dayOfWeek: DateTime.friday);

    DashboardClasses of(DateTime now, {List<Course>? courses}) =>
        DashboardClasses.of(
          classes: [thursday, friday, early],
          courses: courses ?? [buildCourse()],
          now: now,
          timeZone: _cairo,
        );
    List<String> ids(DashboardClasses c) => [
      for (final item in c.today) item.timetableClass.id,
    ];

    test('are those of the local weekday in time order', () {
      expect(ids(of(_now)), ['early', 'late']);
    });

    test('change at local midnight, two hours before UTC midnight', () {
      expect(ids(of(DateTime.utc(2026, 12, 10, 21, 59))), ['early', 'late']);
      expect(ids(of(DateTime.utc(2026, 12, 10, 22))), ['fri']);
    });

    test('hide archived courses, also for "has a timetable"', () {
      final result = of(
        _now,
        courses: [buildCourse(isArchived: true, archivedAt: _now)],
      );
      expect(result.today, isEmpty);
      expect(result.hasTimetable, isFalse);
      expect(of(DateTime.utc(2026, 12, 12, 10)).today, isEmpty);
      expect(of(DateTime.utc(2026, 12, 12, 10)).hasTimetable, isTrue);
    });
  });

  group('next session', () {
    StudySession? next(
      List<StudySession> sessions, {
      List<AcademicTask>? tasks,
      List<Course>? courses,
    }) => nextStudySession(
      sessions: sessions,
      tasks: tasks ?? [buildAcademicTask()],
      courses: courses ?? [buildCourse()],
      now: _now,
    );
    DateTime at(int minutes) => _now.add(Duration(minutes: minutes));

    test('is the earliest planned one, whatever the list order', () {
      expect(
        next([_session('b', start: at(90)), _session('a', start: at(30))])?.id,
        'a',
      );
    });

    test('includes one in progress and drops it exactly at its end', () {
      expect(next([_session('on', start: at(-49))])?.id, 'on');
      expect(next([_session('over', start: at(-50))]), isNull);
    });

    test('ignores completed, missed and cancelled sessions', () {
      expect(
        next([
          for (final status in [
            SessionStatus.completed,
            SessionStatus.missed,
            SessionStatus.cancelled,
          ])
            _session(status.name, start: at(10), status: status),
        ]),
        isNull,
      );
    });

    test('ignores removed or finished tasks and archived courses', () {
      final sessions = [_session('s', start: at(10))];
      expect(next(sessions, tasks: []), isNull);
      expect(
        next(sessions, tasks: [buildAcademicTask(deletedAt: _now)]),
        isNull,
      );
      expect(
        next(
          sessions,
          tasks: [
            buildAcademicTask(
              status: AcademicTaskStatus.completed,
              completedAt: _now,
            ).copyWith(remainingMinutes: 0),
          ],
        ),
        isNull,
      );
      expect(
        next(
          sessions,
          courses: [buildCourse(isArchived: true, archivedAt: _now)],
        ),
        isNull,
      );
    });
  });

  group('next refresh', () {
    DateTime? next(
      DateTime now, {
      String? zone = _cairo,
      List<AcademicTask> tasks = const [],
      List<StudySession> sessions = const [],
    }) => nextDashboardRefresh(
      now: now,
      timeZone: zone,
      tasks: tasks,
      sessions: sessions,
    );

    test('visits noon, 18:00 and midnight of the profile zone', () {
      expect(
        next(DateTime.utc(2026, 12, 10, 8)),
        DateTime.utc(2026, 12, 10, 10),
      );
      expect(next(_now), DateTime.utc(2026, 12, 10, 16));
      expect(
        next(DateTime.utc(2026, 12, 10, 16)),
        DateTime.utc(2026, 12, 10, 22),
      );
    });

    test('is just after a deadline (D-025) and at a session start and end', () {
      final task = buildAcademicTask(
        taskDeadline: _now.add(const Duration(minutes: 5)),
      );
      final session = _session(
        's',
        start: _now.add(const Duration(minutes: 9)),
      );
      final due = next(_now, tasks: [task], sessions: [session])!;
      expect(due, task.deadline.add(const Duration(milliseconds: 1)));
      expect(task.isOverdueAt(due), isTrue);
      final start = next(due, tasks: [task], sessions: [session])!;
      expect(start, session.startAt);
      expect(next(start, sessions: [session]), session.endAt);
    });

    test('ignores finished tasks and sessions', () {
      final soon = _now.add(const Duration(minutes: 5));
      expect(
        next(
          _now,
          tasks: [
            buildAcademicTask(
              taskDeadline: soon,
              status: AcademicTaskStatus.completed,
              completedAt: _now,
            ).copyWith(remainingMinutes: 0),
            buildAcademicTask(taskDeadline: soon, deletedAt: _now),
          ],
          sessions: [
            _session('s', start: soon, status: SessionStatus.cancelled),
          ],
        ),
        DateTime.utc(2026, 12, 10, 16),
      );
    });

    test('midnight survives clock changes (23- and 25-hour days)', () {
      // New York: clocks go forward 2026-03-08 and back 2026-11-01.
      const ny = 'America/New_York';
      expect(
        next(DateTime.utc(2026, 3, 9, 1), zone: ny),
        DateTime.utc(2026, 3, 9, 4),
      );
      expect(
        next(DateTime.utc(2026, 11, 2, 1), zone: ny),
        DateTime.utc(2026, 11, 2, 5),
      );
    });

    test('skips a midnight that the clock change removes', () {
      // Cairo 2026-04-24: 00:00 becomes 01:00, so the day starts at 01:00.
      expect(
        next(DateTime.utc(2026, 4, 23, 20)),
        DateTime.utc(2026, 4, 23, 22),
      );
    });

    test('without a usable zone only instants count', () {
      expect(next(_now, zone: null), isNull);
      expect(next(_now, zone: 'Mars/Base'), isNull);
      final task = buildAcademicTask();
      expect(
        next(_now, zone: 'Mars/Base', tasks: [task]),
        task.deadline.add(const Duration(milliseconds: 1)),
      );
    });
  });
}
