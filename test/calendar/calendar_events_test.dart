// SF-016 (SFP-20): pure calendar rules — recurrence, profile-zone placement,
// deadline and session states, date changes and ordering.

import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/calendar/domain/calendar_events.dart';
import 'package:studyflow/models/models.dart';

import '../models/calendar_fixtures.dart';
import '../models/model_fixtures.dart';

const _cairo = 'Africa/Cairo';

/// Monday 2026-12-14 08:00 UTC = 10:00 in Cairo.
final _now = DateTime.utc(2026, 12, 14, 8);
final _monday = LocalDate(2026, 12, 14);

Course _course(String id, {bool archived = false}) => buildCourse(
  id: id,
  isArchived: archived,
  archivedAt: archived ? updatedAt : null,
).copyWith(code: id.toUpperCase());

AcademicTask _task(
  String id,
  DateTime due, {
  String course = 'c1',
  AcademicTaskStatus status = AcademicTaskStatus.pending,
  DateTime? deletedAt,
}) => buildAcademicTask(
  id: id,
  taskDeadline: due,
  status: status,
  completedAt: status == AcademicTaskStatus.completed ? updatedAt : null,
  deletedAt: deletedAt,
).copyWith(courseId: course);

StudySession _session(
  String id,
  DateTime start,
  DateTime end, {
  SessionStatus status = SessionStatus.planned,
  String course = 'c1',
}) => StudySession(
  id: id,
  taskId: 't1',
  courseId: course,
  startAt: start,
  endAt: end,
  plannedMinutes: end.difference(start).inMinutes,
  status: status,
  isPinned: false,
  planRevision: 1,
);

List<CalendarDay> _build({
  String zone = _cairo,
  List<Course>? courses,
  List<TimetableClass> classes = const [],
  List<AcademicTask> tasks = const [],
  List<StudySession> sessions = const [],
  List<AvailabilityOverride> overrides = const [],
}) => buildCalendarDays(
  from: _monday,
  timeZoneId: zone,
  now: _now,
  courses: courses ?? [_course('c1'), _course('c2')],
  classes: classes,
  tasks: tasks,
  sessions: sessions,
  overrides: overrides,
);

CalendarDay _day(List<CalendarDay> days, int isoWeekday) =>
    days.singleWhere((d) => d.date.isoWeekday == isoWeekday);

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  group('week helpers', () {
    test('weekStartOf returns the Saturday that starts the week', () {
      final saturday = LocalDate(2026, 12, 12);
      for (var i = 0; i < 7; i++) {
        expect(weekStartOf(saturday.addDays(i)), saturday);
      }
      expect(weekStartOf(LocalDate(2027, 1, 1)), LocalDate(2026, 12, 26));
    });

    test('todayIn uses the profile zone, not UTC or the device', () {
      final lateUtc = DateTime.utc(2026, 12, 13, 23, 30);
      expect(todayIn(lateUtc, 'Etc/UTC'), LocalDate(2026, 12, 13));
      expect(todayIn(lateUtc, _cairo), LocalDate(2026, 12, 14));
    });

    test('formatClock pads hours and minutes', () {
      expect(formatClock(545), '09:05');
      expect(formatClock(1440), '24:00');
    });
  });

  group('classes', () {
    test('a weekly class appears on its weekday in every week', () {
      final lecture = buildTimetableClass(
        id: 'k1',
        dayOfWeek: DateTime.wednesday,
      ).copyWith(courseId: 'c1');
      for (final from in [_monday, _monday.addDays(7), _monday.addDays(-35)]) {
        final days = buildCalendarDays(
          from: from,
          timeZoneId: _cairo,
          now: _now,
          courses: [_course('c1')],
          classes: [lecture],
          tasks: const [],
          sessions: const [],
          overrides: const [],
        );
        expect(days, hasLength(7));
        for (final day in days) {
          expect(
            day.events.map((e) => e.timetableClass?.id),
            day.date.isoWeekday == DateTime.wednesday ? ['k1'] : isEmpty,
          );
        }
      }
    });

    test('classes of archived or unknown courses are hidden', () {
      final days = _build(
        courses: [_course('c1'), _course('c2', archived: true)],
        classes: [
          buildTimetableClass(id: 'k1').copyWith(courseId: 'c1'),
          buildTimetableClass(id: 'k2').copyWith(courseId: 'c2'),
          buildTimetableClass(id: 'k3').copyWith(courseId: 'gone'),
        ],
      );
      expect(_day(days, DateTime.monday).events.map((e) => e.sourceId), ['k1']);
    });
  });

  group('deadlines', () {
    test('are placed on the local date and time of the profile zone', () {
      // 22:30 UTC on Sunday = 00:30 on Monday in Cairo (UTC+2).
      final task = _task('t1', DateTime.utc(2026, 12, 13, 22, 30));
      final cairo = buildCalendarDays(
        from: _monday.addDays(-7),
        dayCount: 14,
        timeZoneId: _cairo,
        now: _now,
        courses: [_course('c1')],
        classes: const [],
        tasks: [task],
        sessions: const [],
        overrides: const [],
      );
      final cairoEvent = cairo.expand((d) => d.events).single;
      expect(cairoEvent.date, _monday);
      expect(cairoEvent.startMinute, 30);

      final utc = buildCalendarDays(
        from: _monday.addDays(-7),
        dayCount: 14,
        timeZoneId: 'Etc/UTC',
        now: _now,
        courses: [_course('c1')],
        classes: const [],
        tasks: [task],
        sessions: const [],
        overrides: const [],
      );
      final utcEvent = utc.expand((d) => d.events).single;
      expect(utcEvent.date, LocalDate(2026, 12, 13));
      expect(utcEvent.startMinute, 22 * 60 + 30);
    });

    test('show completed, overdue or normal state', () {
      final days = _build(
        tasks: [
          _task(
            'done',
            DateTime.utc(2026, 12, 14, 6),
            status: AcademicTaskStatus.completed,
          ),
          _task('late', DateTime.utc(2026, 12, 14, 7)),
          _task('soon', DateTime.utc(2026, 12, 14, 12)),
        ],
      );
      final states = {
        for (final e in _day(days, DateTime.monday).events) e.sourceId: e.state,
      };
      expect(states, {
        'done': CalendarEventState.completed,
        'late': CalendarEventState.overdue,
        'soon': CalendarEventState.normal,
      });
    });

    test('deleted tasks, archived courses and other weeks are left out', () {
      final days = _build(
        courses: [_course('c1'), _course('c2', archived: true)],
        tasks: [
          _task(
            'deleted',
            DateTime.utc(2026, 12, 15, 10),
            deletedAt: updatedAt,
          ),
          _task('archived', DateTime.utc(2026, 12, 15, 10), course: 'c2'),
          _task('nextWeek', DateTime.utc(2026, 12, 22, 10)),
          _task('kept', DateTime.utc(2026, 12, 15, 10)),
        ],
      );
      expect(days.expand((d) => d.events).map((e) => e.sourceId), ['kept']);
    });
  });

  group('study sessions', () {
    test('show placed sessions and derive missed and done states', () {
      final days = _build(
        sessions: [
          _session(
            'past',
            DateTime.utc(2026, 12, 14, 5),
            DateTime.utc(2026, 12, 14, 6),
          ),
          _session(
            'done',
            DateTime.utc(2026, 12, 14, 6),
            DateTime.utc(2026, 12, 14, 7),
            status: SessionStatus.completed,
          ),
          _session(
            'next',
            DateTime.utc(2026, 12, 14, 15),
            DateTime.utc(2026, 12, 14, 16),
          ),
          _session(
            'cancelled',
            DateTime.utc(2026, 12, 14, 16),
            DateTime.utc(2026, 12, 14, 17),
            status: SessionStatus.cancelled,
          ),
          _session(
            'archived',
            DateTime.utc(2026, 12, 14, 16),
            DateTime.utc(2026, 12, 14, 17),
            course: 'gone',
          ),
        ],
      );
      final monday = _day(days, DateTime.monday).events;
      expect(monday.map((e) => (e.sourceId, e.state, e.startMinute)), [
        ('past', CalendarEventState.missed, 7 * 60),
        ('done', CalendarEventState.completed, 8 * 60),
        ('next', CalendarEventState.normal, 17 * 60),
      ]);
    });

    test('a session past midnight is shown until midnight of its start', () {
      final days = _build(
        sessions: [
          _session(
            'late',
            DateTime.utc(2026, 12, 15, 21),
            DateTime.utc(2026, 12, 15, 22, 30),
          ),
        ],
      );
      final event = _day(days, DateTime.tuesday).events.single;
      expect(event.startMinute, 23 * 60);
      expect(event.endMinute, 24 * 60);
      expect(_day(days, DateTime.wednesday).events, isEmpty);
    });
  });

  group('date changes', () {
    test('busy periods become entries and the day keeps its override', () {
      final override = AvailabilityOverride(
        localDate: LocalDate(2026, 12, 17),
        blockedSlots: [MinuteRange(780, 840)],
        updatedAt: updatedAt,
      );
      final thursday = _day(_build(overrides: [override]), DateTime.thursday);
      expect(thursday.override, same(override));
      expect(thursday.isUnavailableAllDay, isFalse);
      expect(thursday.hasDifferentTimes, isFalse);
      final busy = thursday.events.single;
      expect(busy.kind, CalendarEventKind.busy);
      expect((busy.startMinute, busy.endMinute), (780, 840));
      expect(busy.override, same(override));
    });

    test('"not available" and "different times" are reported', () {
      final days = _build(
        overrides: [
          AvailabilityOverride(
            localDate: LocalDate(2026, 12, 15),
            availableSlots: const [],
            updatedAt: updatedAt,
          ),
          AvailabilityOverride(
            localDate: LocalDate(2026, 12, 16),
            availableSlots: [MinuteRange(1080, 1200)],
            updatedAt: updatedAt,
          ),
          AvailabilityOverride(
            localDate: LocalDate(2026, 12, 30),
            availableSlots: const [],
            updatedAt: updatedAt,
          ),
        ],
      );
      expect(_day(days, DateTime.tuesday).isUnavailableAllDay, isTrue);
      expect(_day(days, DateTime.wednesday).hasDifferentTimes, isTrue);
      expect(days.where((d) => d.override != null), hasLength(2));
    });
  });

  test('entries are ordered by time, then kind, then ID', () {
    final days = _build(
      classes: [
        buildTimetableClass(
          id: 'k1',
          startMinute: 600,
          endMinute: 690,
        ).copyWith(courseId: 'c1'),
        buildTimetableClass(
          id: 'k0',
          startMinute: 540,
          endMinute: 600,
        ).copyWith(courseId: 'c2'),
      ],
      tasks: [_task('t1', DateTime.utc(2026, 12, 14, 8))],
      sessions: [
        _session(
          's1',
          DateTime.utc(2026, 12, 14, 8),
          DateTime.utc(2026, 12, 14, 9),
        ),
      ],
      overrides: [
        AvailabilityOverride(
          localDate: _monday,
          blockedSlots: [MinuteRange(600, 630)],
          updatedAt: updatedAt,
        ),
      ],
    );
    expect(
      _day(
        days,
        DateTime.monday,
      ).events.map((e) => '${e.kind.name}:${e.startMinute}'),
      [
        'academicClass:540',
        'academicClass:600',
        'studySession:600',
        'busy:600',
        'deadline:600',
      ],
    );
  });
}
