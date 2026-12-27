// Scheduling regression and edge cases (SF-036), on top of TC-01 … TC-18.
//
// The random weeks are built from fixed seeds, so a failure prints the seed
// that reproduces it. TEST DATA ONLY.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/planner/data/planner_profile_time.dart';
import 'package:studyflow/features/planner/data/planner_snapshot.dart';
import 'package:studyflow/features/planner/domain/engine/priority_calculator.dart';
import 'package:studyflow/features/planner/domain/engine/scheduling_engine.dart';
import 'package:studyflow/features/planner/domain/engine/time_slot_generator.dart';
import 'package:studyflow/features/planner/domain/plan_result.dart';
import 'package:studyflow/features/planner/domain/planner_input.dart';
import 'package:studyflow/models/models.dart';

import 'fixtures/planner_fixtures.dart';

const _engine = SchedulingEngine();
final _stamp = DateTime.utc(2026, 1, 1);

int _minutes(ProposedSession s) =>
    s.slot.end.difference(s.slot.start).inMinutes;

/// What the student has stored, as the planner repository reads it.
PlannerSnapshot _stored(
  DateTime now,
  String zone, {
  required Map<int, List<MinuteRange>> days,
  required List<AcademicTask> tasks,
  List<TimetableClass> classes = const [],
  List<AvailabilityOverride> overrides = const [],
  List<StudySession> sessions = const [],
  List<StudyLog> logs = const [],
  UserSettings? settings,
}) => PlannerSnapshot(
  state: const PlannerState(
    planRevision: 1,
    inputRevision: 2,
    generatedFromInputRevision: 1,
  ),
  timeZone: zone,
  readDay: LocalDate.fromDateTime(profileWallTime(now, zone)),
  tasks: tasks,
  courses: [
    Course(
      id: 'course',
      name: 'Course',
      difficulty: CourseDifficulty.medium,
      color: '#635BDB',
      isArchived: false,
      createdAt: _stamp,
      updatedAt: _stamp,
    ),
  ],
  classes: classes,
  availability: StudyAvailability(days: days, updatedAt: _stamp),
  overrides: overrides,
  settings: settings ?? UserSettings.defaults(updatedAt: _stamp),
  sessions: sessions,
  logs: logs,
);

AcademicTask _task(
  String id, {
  required DateTime deadline,
  required int remaining,
  AcademicTaskPriority priority = AcademicTaskPriority.medium,
}) => AcademicTask(
  id: id,
  courseId: 'course',
  title: id,
  type: AcademicTaskType.assignment,
  deadline: deadline,
  priority: priority,
  estimatedMinutes: 400,
  remainingMinutes: remaining,
  status: AcademicTaskStatus.pending,
  source: AcademicTaskSource.manual,
  createdAt: _stamp,
  updatedAt: _stamp,
);

/// Up to [max] intervals, some of them only a few minutes long.
List<MinuteRange> _ranges(Random r, int max) => MinuteRange.normalize([
  for (var i = r.nextInt(max + 1); i > 0; i--)
    () {
      final start = r.nextInt(1439);
      final length = 1 + r.nextInt(r.nextBool() ? 20 : 300);
      return MinuteRange(start, min(1440, start + length));
    }(),
]);

PlannerSnapshot _randomWeek(Random r, DateTime now, String zone) {
  final today = LocalDate.fromDateTime(profileWallTime(now, zone));
  return _stored(
    now,
    zone,
    days: {for (var day = 1; day <= 7; day++) day: _ranges(r, 4)},
    tasks: [
      for (var i = 0; i <= r.nextInt(5); i++)
        _task(
          't$i',
          deadline: now.add(Duration(minutes: r.nextInt(14400) - 200)),
          remaining: r.nextInt(8) == 0 ? 0 : 1 + r.nextInt(400),
          priority: AcademicTaskPriority.values[r.nextInt(3)],
        ),
    ],
    classes: [
      for (var i = 0; i < r.nextInt(4); i++)
        TimetableClass(
          id: 'class$i',
          courseId: 'course',
          type: TimetableClassType.lecture,
          dayOfWeek: 1 + r.nextInt(7),
          startMinute: 480 + 90 * i,
          endMinute: 570 + 90 * i,
          createdAt: _stamp,
          updatedAt: _stamp,
        ),
    ],
    overrides: [
      if (r.nextBool())
        AvailabilityOverride(
          localDate: today.addDays(r.nextInt(7)),
          availableSlots: r.nextBool() ? _ranges(r, 3) : null,
          blockedSlots: _ranges(r, 2),
          updatedAt: _stamp,
        ),
    ],
    logs: [
      if (r.nextBool())
        StudyLog(
          id: 'log',
          taskId: 't0',
          courseId: 'course',
          studiedAt: now,
          actualMinutes: 1 + r.nextInt(120),
          method: StudyLogMethod.manual,
          createdAt: now,
        ),
    ],
    settings: UserSettings.defaults(updatedAt: _stamp).copyWith(
      sessionMinutes: [15, 25, 50, 90][r.nextInt(4)],
      breakMinutes: [5, 10, 15, 30][r.nextInt(4)],
      dailyLimitMinutes: [60, 120, 240, 480][r.nextInt(4)],
    ),
  );
}

/// The same week later, with [accepted] stored as the plan and some of its
/// sessions pinned. Sessions around the new time are ongoing or missed.
PlannerSnapshot _afterAccepting(
  Random r,
  PlannerSnapshot week,
  List<StudySession> accepted,
  DateTime later,
) => PlannerSnapshot(
  state: week.state,
  timeZone: week.timeZone,
  readDay: LocalDate.fromDateTime(profileWallTime(later, week.timeZone)),
  tasks: week.tasks,
  courses: week.courses,
  classes: week.classes,
  availability: week.availability,
  overrides: week.overrides,
  settings: week.settings,
  logs: week.logs,
  sessions: [
    for (final (i, s) in accepted.indexed)
      StudySession(
        id: 's$i',
        taskId: s.taskId,
        courseId: s.courseId,
        startAt: s.startAt,
        endAt: s.endAt,
        plannedMinutes: s.plannedMinutes,
        status: SessionStatus.planned,
        isPinned: r.nextBool(),
        planRevision: 1,
      ),
  ],
);

/// Every planning rule, checked without the engine's own validator.
void _expectRulesKept(PlanInput input, PlanResult plan) {
  final fixed = [
    for (final s in input.ongoing)
      (task: s.taskId, start: s.startAt, end: s.endAt),
  ];
  final all = [
    ...fixed,
    for (final s in plan.sessions)
      (task: s.taskId, start: s.slot.start, end: s.slot.end),
  ]..sort((a, b) => a.start.compareTo(b.start));
  int total(Iterable<({String task, DateTime start, DateTime end})> sessions) =>
      sessions.fold(0, (sum, s) => sum + s.end.difference(s.start).inMinutes);

  for (final s in plan.sessions) {
    final task = input.tasks.singleWhere((t) => t.id == s.taskId);
    final date = LocalDate.fromDateTime(s.slot.start);
    final start = minuteOfDay(s.slot.start);
    final end = start + _minutes(s);
    final override = input.overrides[date];
    final open = override?.availableSlots ?? input.weekly.days[date.isoWeekday];
    expect(s.slot.end.isAfter(task.deadline), isFalse, reason: 'deadline');
    if (!s.isPinned) {
      final earliest = input.now.add(const Duration(minutes: 5));
      expect(s.slot.start.isBefore(earliest), isFalse, reason: 'review time');
    }
    expect(
      open!.any((o) => o.startMinute <= start && end <= o.endMinute),
      isTrue,
      reason: 'availability',
    );
    expect(
      [
        ...?override?.blockedSlots,
        for (final c in input.classes)
          if (c.dayOfWeek == date.isoWeekday) c.time,
      ].any((b) => b.startMinute < end && start < b.endMinute),
      isFalse,
      reason: 'class or busy time',
    );
  }
  for (var i = 1; i < all.length; i++) {
    final sameDay =
        LocalDate.fromDateTime(all[i - 1].start) ==
        LocalDate.fromDateTime(all[i].start);
    expect(
      all[i].start.difference(all[i - 1].end).inMinutes,
      greaterThanOrEqualTo(sameDay ? input.prefs.breakMinutes : 0),
      reason: 'break',
    );
  }
  for (final date in horizonDates(input)) {
    final planned = plan.sessions.where(
      (s) => LocalDate.fromDateTime(s.slot.start) == date,
    );
    if (planned.isEmpty) continue;
    final logged = date == LocalDate.fromDateTime(input.now)
        ? input.logsToday.fold(0, (sum, log) => sum + log.actualMinutes)
        : 0;
    expect(
      logged + total(all.where((s) => LocalDate.fromDateTime(s.start) == date)),
      lessThanOrEqualTo(input.prefs.dailyLimitMinutes),
      reason: 'daily limit',
    );
  }

  // Planned + reported as missing is exactly the remaining work, and time is
  // never reported as missing while some of it is still free.
  final left = generateFreeTime(
    PlanInput(
      now: input.now,
      timeZone: input.timeZone,
      tasks: input.tasks,
      classes: input.classes,
      weekly: input.weekly,
      overrides: input.overrides,
      ongoing: input.ongoing,
      logsToday: input.logsToday,
      prefs: input.prefs,
      pinned: [
        for (final s in plan.sessions)
          pinnedSession('p', startAt: s.slot.start, minutes: _minutes(s)),
      ],
    ),
  );
  for (final task in input.tasks) {
    final planned = total(all.where((s) => s.task == task.id));
    if (isOverdue(task, input.now) || task.remainingMinutes == 0) {
      expect(plan.sessions.where((s) => s.taskId == task.id), isEmpty);
      continue;
    }
    final missing = plan.warnings
        .where((w) => w.taskId == task.id)
        .fold(0, (sum, w) => sum + (w.missingMinutes ?? 0));
    expect(planned + missing, task.remainingMinutes, reason: 'workload');
    if (missing > 0) {
      expect(usableMinutesBefore(left, task.deadline), 0, reason: 'unused');
    }
  }
}

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  group('Random weeks keep every rule and can be accepted', () {
    const cairo = 'Africa/Cairo';
    const newYork = 'America/New_York';
    final weeks = {
      'normal week': (DateTime.utc(2026, 12, 7, 5), cairo),
      'Cairo clocks go forward': (DateTime.utc(2026, 4, 22, 5), cairo),
      'Cairo clocks go back': (DateTime.utc(2026, 10, 27, 5), cairo),
      'New York clocks go forward': (DateTime.utc(2027, 3, 11, 12), newYork),
      'New York clocks go back': (DateTime.utc(2026, 10, 29, 12), newYork),
    };
    for (final MapEntry(key: name, value: (base, zone)) in weeks.entries) {
      test(name, () {
        for (var seed = 0; seed < 300; seed++) {
          final r = Random(seed);
          try {
            final now = base.add(Duration(seconds: r.nextInt(3600 * 20)));
            final week = _randomWeek(r, now, zone);
            final first = _engine.generatePlan(week.inputAt(now));
            _expectRulesKept(week.inputAt(now), first);
            final accepted = week.validateProposal(first.sessions, now);

            // Replan later, around ongoing and pinned sessions.
            final later = now.add(Duration(minutes: r.nextInt(3 * 1440)));
            final next = _afterAccepting(r, week, accepted, later);
            final input = next.inputAt(later);
            final second = _engine.generatePlan(input);
            _expectRulesKept(input, second);
            next.validateProposal(second.sessions, later);
          } catch (error, stack) {
            fail('seed $seed: $error\n$stack');
          }
        }
      });
    }
  });

  group('Clock change inside the study time', () {
    /// The student studies 22:00-24:00 and 00:00-02:00 every day.
    List<String> plan(DateTime now) {
      final week = _stored(
        now,
        'Africa/Cairo',
        days: {
          for (var day = 1; day <= 7; day++)
            day: [MinuteRange(0, 120), MinuteRange(1320, 1440)],
        },
        tasks: [
          _task(
            'essay',
            deadline: now.add(const Duration(days: 3)),
            remaining: 400,
          ),
        ],
      );
      final result = _engine.generatePlan(week.inputAt(now));
      expect(week.validateProposal(result.sessions, now), isNotEmpty);
      return [
        for (final s in result.sessions)
          '${s.slot.start.day} ${MinuteRange(minuteOfDay(s.slot.start), minuteOfDay(s.slot.start) + _minutes(s))}',
      ];
    }

    test('the repeated hour is left out, the rest of the plan stays', () {
      // Thursday 29 October 2026, 24:00 -> 23:00.
      expect(plan(DateTime.utc(2026, 10, 29, 10)), [
        '29 22:00–22:50',
        '30 00:00–00:50',
        '30 01:00–01:50',
        '30 22:00–22:50',
        '30 23:00–23:50',
        '31 00:00–00:50',
        '31 01:00–01:50',
        '31 22:00–22:50',
      ]);
    });

    test('the skipped hour is left out, the rest of the plan stays', () {
      // Friday 24 April 2026, 00:00 -> 01:00.
      expect(plan(DateTime.utc(2026, 4, 23, 10)), [
        '23 22:00–22:50',
        '23 23:00–23:50',
        '24 01:00–01:50',
        '24 22:00–22:50',
        '24 23:00–23:50',
        '25 00:00–00:50',
        '25 01:00–01:50',
        '25 22:00–22:50',
      ]);
    });
  });

  group('Minute boundaries', () {
    PlanResult plan({
      required DateTime deadline,
      int remaining = 50,
      List<StudySession> pinned = const [],
    }) => _engine.generatePlan(
      PlanInput(
        now: fixtureNow,
        timeZone: 'Africa/Cairo',
        weekly: eveningsEveryDay, // 17:00-21:00
        tasks: [task('essay', deadline: deadline, remainingMinutes: remaining)],
        pinned: pinned,
      ),
    );

    test('a deadline inside a slot gives a partial session and a shortage', () {
      final result = plan(deadline: dayAt(0, 17, 10));
      expect(result.sessions.single.slot.start, dayAt(0, 17));
      expect(result.sessions.single.slot.end, dayAt(0, 17, 10));
      expect(result.warnings.single.type, PlanWarningType.shortage);
      expect(result.warnings.single.missingMinutes, 40);
    });

    test('a deadline at the start of the slot leaves no time', () {
      expect(plan(deadline: dayAt(0, 17)).sessions, isEmpty);
      expect(_minutes(plan(deadline: dayAt(0, 17, 1)).sessions.single), 1);
    });

    test('the break before a pinned session is exact to the minute', () {
      List<ProposedSession> around(DateTime pinStart) => plan(
        deadline: dayAt(0, 23),
        remaining: 150,
        pinned: [pinnedSession('pin', startAt: pinStart, minutes: 50)],
      ).sessions;

      final exact = around(dayAt(0, 18)); // 17:00-17:50 + 10 min just fits
      expect(exact.map((s) => s.slot.start), [
        dayAt(0, 17),
        dayAt(0, 18),
        dayAt(0, 19),
      ]);
      expect(exact.map(_minutes), [50, 50, 50]);
      expect(_minutes(around(dayAt(0, 17, 59)).first), 49);
    });
  });
}
