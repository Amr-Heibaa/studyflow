// Engine regression tests TC-01 … TC-18 (docs/SCHEDULING_ENGINE.md).
//
// Tests still marked `skip:` belong to a later task and are NOT passes.
// SF-017 (free time + conflict validation) turned on TC-02/04/06/09/18,
// SF-018 (scoring + deadline protection) TC-08,
// SF-019 (plan generator) TC-01/03/05/10/11/14/15/17.
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/planner/domain/engine/conflict_validator.dart';
import 'package:studyflow/features/planner/domain/engine/deadline_protector.dart';
import 'package:studyflow/features/planner/domain/engine/priority_calculator.dart';
import 'package:studyflow/features/planner/domain/engine/scheduling_engine.dart';
import 'package:studyflow/features/planner/domain/plan_result.dart';
import 'package:studyflow/features/planner/domain/engine/time_slot_generator.dart';
import 'package:studyflow/features/planner/domain/planner_input.dart';
import 'package:studyflow/features/planner/domain/time_slot.dart';

import 'package:studyflow/models/study_session.dart';

import 'fixtures/planner_fixtures.dart';

String _notYet(String task) => 'Not implemented yet — $task';

/// Free slots of one horizon day as text, e.g. ['18:00–21:00'].
List<String> freeOn(PlanInput input, int daysFromToday) =>
    generateFreeTime(input)[daysFromToday].slots.map((r) => '$r').toList();

PlanInput evenings({
  DateTime? now,
  List<ClassSlot> classes = const [],
  List<LoggedStudy> logsToday = const [],
}) => PlanInput(
  now: now ?? fixtureNow,
  timeZone: 'Africa/Cairo',
  tasks: const [],
  weekly: eveningsEveryDay,
  classes: classes,
  logsToday: logsToday,
);

/// TC-08 setup with tight capacity: Monday free only 17:00–18:40,
/// Tuesday blocked, quiz due Tuesday 10:00, project due Saturday.
({PlanTask pick, PlanTask quiz, List<PlanTask> tasks, List<DayFreeTime> free})
quizVsProject({int quizMinutes = 90}) {
  final quiz = task(
    'quiz',
    deadline: dayAt(1, 10),
    remainingMinutes: quizMinutes,
    priority: PlanLevel.low,
  );
  final project = task(
    'project',
    deadline: dayAt(5, 23, 59),
    remainingMinutes: 300,
    priority: PlanLevel.high,
    difficulty: PlanLevel.high,
  );
  final input = PlanInput(
    now: fixtureNow,
    timeZone: 'Africa/Cairo',
    tasks: [quiz, project],
    weekly: WeeklyAvailability({
      for (var day = 1; day <= 7; day++)
        day: [
          day == DateTime.monday
              ? MinuteRange(1020, 1120)
              : MinuteRange(1020, 1260),
        ],
    }),
    overrides: {LocalDate(2026, 12, 8): const DateOverride(availableSlots: [])},
  );
  final free = generateFreeTime(input);
  final scores = [
    for (final t in input.tasks)
      scoreTask(
        t,
        now: fixtureNow,
        usableMinutes: usableMinutesBefore(free, t.deadline),
      ),
  ]..sort(compareScores);
  return (pick: scores.first.task, quiz: quiz, tasks: input.tasks, free: free);
}

const engine = SchedulingEngine();

int plannedMinutes(PlanResult r, String taskId) => r.sessions
    .where((s) => s.taskId == taskId)
    .fold(0, (sum, s) => sum + s.slot.end.difference(s.slot.start).inMinutes);

List<PlanWarningType> warningTypes(PlanResult r, String taskId) =>
    r.warnings.where((w) => w.taskId == taskId).map((w) => w.type).toList();

PlanInput oneTask(PlanTask t, {List<StudySession> pinned = const []}) =>
    PlanInput(
      now: fixtureNow,
      timeZone: 'Africa/Cairo',
      tasks: [t],
      weekly: eveningsEveryDay,
      pinned: pinned,
    );

void main() {
  group('Planner engine regression', () {
    test('TC-01 normal week: all work planned within the rules', () {
      final input = normalWeekFixture();
      final r = engine.generatePlan(input);

      expect(plannedMinutes(r, 'essay'), 120);
      expect(plannedMinutes(r, 'lab-report'), 90);
      expect(r.warnings, isEmpty);
      for (var i = 0; i < r.sessions.length; i++) {
        final s = r.sessions[i];
        final t = input.tasks.firstWhere((t) => t.id == s.taskId);
        expect(s.slot.end.isAfter(t.deadline), isFalse);
        expect(s.slot.start.hour >= 17 && s.slot.end.hour <= 21, isTrue);
        if (i > 0) {
          expect(r.sessions[i - 1].slot.overlaps(s.slot), isFalse);
        }
      }
    });
    test('TC-02 no availability ⇒ no free time on any day', () {
      final input = PlanInput(
        now: fixtureNow,
        timeZone: 'Africa/Cairo',
        tasks: const [],
      );
      for (final day in generateFreeTime(input)) {
        expect(day.slots, isEmpty);
        expect(day.capacityMinutes, 0);
      }
    });
    test('TC-03 partial shortage: partial plan plus a warning', () {
      final r = engine.generatePlan(shortageFixture());

      expect(plannedMinutes(r, 'big-project'), 100); // Mon + Tue 18:00–18:50
      final w = r.warnings.single;
      expect(w.type, PlanWarningType.shortage);
      expect(w.missingMinutes, 500);
    });
    test('TC-04 classes are removed from free time and block moves', () {
      final lecture = ClassSlot(
        id: 'lecture-wed',
        dayOfWeek: DateTime.wednesday,
        time: MinuteRange(1020, 1080),
      );
      final input = evenings(classes: [lecture]);

      expect(freeOn(input, 2), ['18:00–21:00']); // Wednesday
      expect(freeOn(input, 1), ['17:00–21:00']); // Tuesday untouched
      expect(
        validateSession(
          input,
          task: task('essay', deadline: dayAt(4, 23), remainingMinutes: 120),
          slot: TimeSlot(dayAt(2, 17, 30), dayAt(2, 18, 20)),
        ),
        contains('It overlaps one of your classes.'),
      );
    });
    test('TC-05 65 min with 50-min sessions ⇒ 50 + 15', () {
      final r = engine.generatePlan(
        oneTask(task('essay', deadline: dayAt(3, 23), remainingMinutes: 65)),
      );
      expect(
        r.sessions.map((s) => s.slot.end.difference(s.slot.start).inMinutes),
        [50, 15],
      );
    });
    test('TC-06 logged + planned never exceed the daily limit', () {
      final input = evenings(
        logsToday: [
          LoggedStudy(
            taskId: 'essay',
            studiedAt: dayAt(0, 8),
            actualMinutes: 200,
          ),
        ],
      );
      final days = generateFreeTime(input);

      expect(days[0].capacityMinutes, 40); // 240 limit − 200 logged
      expect(days[1].capacityMinutes, 240);
      expect(
        validateSession(
          input,
          task: task('essay', deadline: dayAt(4, 23), remainingMinutes: 300),
          slot: TimeSlot(dayAt(0, 17), dayAt(0, 17, 50)),
        ),
        contains('It goes over your daily study limit.'),
      );
    });
    test(
      'TC-07 missed session ⇒ recovery proposal, accepted plan unchanged',
      () {},
      skip: _notYet('SF-026'),
    );
    test('TC-08 imminent quiz protected ahead of a higher-score project', () {
      final c = quizVsProject();
      expect(c.pick.id, 'project'); // project has the higher score

      final next = protectDeadlines(
        pick: c.pick,
        candidates: c.tasks,
        need: {'quiz': 90, 'project': 300},
        freeTime: c.free,
        prefs: const StudyPreferences(),
      );
      expect(next.id, 'quiz');
    });
    test('TC-09 invalid manual move refused with reason', () {
      final input = pinnedFixture();
      final essay = input.tasks.single;
      final others = [input.pinned.firstWhere((s) => s.id == 'pin-valid')];

      expect(
        validateSession(
          input,
          task: essay,
          slot: TimeSlot(dayAt(0, 7), dayAt(0, 7, 50)),
          otherSessions: others,
        ),
        containsAll([
          'This time has already passed.',
          'It is outside your available study time.',
        ]),
      );
      expect(
        validateSession(
          input,
          task: essay,
          slot: TimeSlot(dayAt(5, 18), dayAt(5, 18, 50)),
          otherSessions: others,
        ),
        contains('The session ends after the task deadline.'),
      );
      expect(
        validateSession(
          input,
          task: essay,
          slot: TimeSlot(dayAt(3, 18), dayAt(3, 18, 50)),
          otherSessions: others,
        ),
        isEmpty,
      );
    });
    test('TC-10 completed task not scheduled, even with a pin', () {
      // Completed tasks are left out of PlanInput.tasks (contract); a pin
      // that still points to one is reported, not kept.
      final r = engine.generatePlan(
        oneTask(
          task('essay', deadline: dayAt(3, 23), remainingMinutes: 50),
          pinned: [
            StudySession(
              id: 'old-pin',
              taskId: 'done-task',
              courseId: 'course-a',
              startAt: dayAt(1, 17),
              endAt: dayAt(1, 17, 50),
              plannedMinutes: 50,
              status: SessionStatus.planned,
              isPinned: true,
              planRevision: 1,
            ),
          ],
        ),
      );
      expect(r.sessions.where((s) => s.taskId == 'done-task'), isEmpty);
      expect(warningTypes(r, 'done-task'), [PlanWarningType.invalidPin]);
    });
    test('TC-11 invalid and oversized pins flagged, total ≤ remaining', () {
      final r = engine.generatePlan(pinnedFixture());
      expect(r.sessions.where((s) => s.isPinned).map((s) => s.slot.start), [
        dayAt(1, 17),
      ]);
      expect(
        r.warnings.map((w) => w.sessionId),
        containsAll(['pin-past', 'pin-class-clash']),
      );
      expect(plannedMinutes(r, 'essay'), 120);

      final oversized = engine.generatePlan(
        oneTask(
          task('essay', deadline: dayAt(5, 23), remainingMinutes: 120),
          pinned: [
            pinnedSession('pin-1', startAt: dayAt(1, 17), minutes: 100),
            pinnedSession('pin-2', startAt: dayAt(2, 17), minutes: 100),
          ],
        ),
      );
      expect(oversized.warnings.single.sessionId, 'pin-2');
      expect(plannedMinutes(oversized, 'essay'), 120);
    });
    // TC-12: planner_providers_test.dart and the emulator repository suite.
    // The UI regression is in planner_screens_test.dart (SF-025).
    test(
      'TC-13 timer finish recorded twice ⇒ one log',
      () {},
      skip: _notYet('SF-027 / SF-026'),
    );
    test('TC-14 overdue only after the exact deadline (D-025)', () {
      PlanResult at(int minutesFromNow) => engine.generatePlan(
        oneTask(
          task(
            'quiz',
            deadline: fixtureNow.add(Duration(minutes: minutesFromNow)),
            remainingMinutes: 60,
          ),
        ),
      );
      expect(warningTypes(at(-1), 'quiz'), [PlanWarningType.overdue]);
      expect(warningTypes(at(0), 'quiz'), [PlanWarningType.shortage]);
      expect(warningTypes(at(1), 'quiz'), [PlanWarningType.shortage]);
    });
    test('TC-15 remaining 0 but incomplete ⇒ prompt, not scheduled', () {
      final r = engine.generatePlan(
        oneTask(task('essay', deadline: dayAt(3, 23), remainingMinutes: 0)),
      );
      expect(r.sessions, isEmpty);
      expect(warningTypes(r, 'essay'), [PlanWarningType.zeroRemaining]);
    });
    // TC-16: planner_providers_test.dart and the emulator repository suite.
    test('TC-17 deadline beyond 7 days ⇒ backlog note, not a miss', () {
      final r = engine.generatePlan(
        oneTask(
          task('thesis', deadline: dayAt(20, 12), remainingMinutes: 2000),
        ),
      );
      expect(warningTypes(r, 'thesis'), [PlanWarningType.backlog]);
      expect(
        r.warnings.single.missingMinutes,
        2000 - plannedMinutes(r, 'thesis'),
      );
    });
    test('TC-18 break buffers around pinned sessions', () {
      final input = pinnedFixture(); // pin Tue 17:00–17:50, break 10 min
      final others = [input.pinned.firstWhere((s) => s.id == 'pin-valid')];

      expect(freeOn(input, 1), ['18:00–21:00']);
      expect(
        validateSession(
          input,
          task: input.tasks.single,
          slot: TimeSlot(dayAt(1, 17, 55), dayAt(1, 18, 45)),
          otherSessions: others,
        ),
        contains('Leave a 10-minute break between study sessions.'),
      );
    });
  });

  group('Free time edge cases (SF-017)', () {
    test('horizon is 7 calendar days from today, across month end', () {
      final dates = horizonDates(evenings(now: DateTime(2026, 12, 28, 9)));
      expect(dates.first, LocalDate(2026, 12, 28));
      expect(dates.last, LocalDate(2027, 1, 3));
      expect(dates, hasLength(7));
    });

    test('time already gone and the 5 review minutes are not free', () {
      expect(freeOn(evenings(now: dayAt(0, 18, 30)), 0), ['18:35–21:00']);
      // A partly-gone minute counts as gone.
      final withSeconds = DateTime(2026, 12, 7, 18, 30, 20);
      expect(freeOn(evenings(now: withSeconds), 0), ['18:36–21:00']);
      expect(freeOn(evenings(now: dayAt(0, 18, 30)), 1), ['17:00–21:00']);
    });

    test('review minutes continue after midnight', () {
      final input = PlanInput(
        now: dayAt(0, 23, 57),
        timeZone: 'Africa/Cairo',
        tasks: const [],
        weekly: WeeklyAvailability({
          for (var day = 1; day <= 7; day++) day: [MinuteRange(0, 1440)],
        }),
      );
      expect(freeOn(input, 0), isEmpty);
      expect(freeOn(input, 1), ['00:02–24:00']);
    });

    test('overlapping availability is merged into sorted slots', () {
      final input = PlanInput(
        now: fixtureNow,
        timeZone: 'Africa/Cairo',
        tasks: const [],
        weekly: WeeklyAvailability({
          DateTime.tuesday: [
            MinuteRange(1080, 1260),
            MinuteRange(600, 660),
            MinuteRange(1020, 1140),
          ],
        }),
      );
      expect(freeOn(input, 1), ['10:00–11:00', '17:00–21:00']);
    });

    test('an override replaces weekly time and blocks busy periods', () {
      final input = PlanInput(
        now: fixtureNow,
        timeZone: 'Africa/Cairo',
        tasks: const [],
        weekly: eveningsEveryDay,
        overrides: {
          LocalDate(2026, 12, 8): DateOverride(
            availableSlots: [MinuteRange(600, 720)],
            blockedSlots: [MinuteRange(630, 660)],
          ),
        },
      );
      expect(freeOn(input, 1), ['10:00–10:30', '11:00–12:00']);
    });

    test('a session crossing midnight is refused', () {
      expect(
        validateSession(
          evenings(),
          task: task('essay', deadline: dayAt(4, 23), remainingMinutes: 120),
          slot: TimeSlot(dayAt(1, 23, 30), dayAt(2, 0, 20)),
        ),
        contains('A session must end on the same day it starts.'),
      );
    });
  });

  group('Scoring and deadline protection (SF-018)', () {
    test('urgency thresholds follow the spec table', () {
      expect(urgencyFor(11.9), 100);
      expect(urgencyFor(12), 90);
      expect(urgencyFor(24), 90);
      expect(urgencyFor(24.1), 75);
      expect(urgencyFor(48), 75);
      expect(urgencyFor(72), 60);
      expect(urgencyFor(168), 40);
      expect(urgencyFor(168.1), 15);
    });

    test('score stays within 0–100 and ties break by deadline then ID', () {
      final top = scoreTask(
        task(
          'a',
          deadline: dayAt(0, 12),
          remainingMinutes: 600,
          priority: PlanLevel.high,
          difficulty: PlanLevel.high,
        ),
        now: fixtureNow,
        usableMinutes: 0,
      );
      final low = scoreTask(
        task(
          'b',
          deadline: dayAt(30, 12),
          remainingMinutes: 0,
          priority: PlanLevel.low,
          difficulty: PlanLevel.low,
        ),
        now: fixtureNow,
        usableMinutes: 240,
      );
      expect(top.score, 100);
      expect(low.score, closeTo(14.75, 0.001));

      TaskScore same(String id, int day) => scoreTask(
        task(id, deadline: dayAt(day, 12), remainingMinutes: 60),
        now: fixtureNow,
        usableMinutes: 240,
      );
      final sorted = [same('z', 3), same('b', 3), same('a', 3)]
        ..sort(compareScores);
      expect(sorted.map((s) => s.task.id), ['a', 'b', 'z']);
    });

    test('partial feasible time still goes to the earlier deadline', () {
      // Quiz needs 120 min but at most 90 fit before its deadline.
      final c = quizVsProject(quizMinutes: 120);
      final next = protectDeadlines(
        pick: c.pick,
        candidates: c.tasks,
        need: {'quiz': 120, 'project': 300},
        freeTime: c.free,
        prefs: const StudyPreferences(),
      );
      expect(next.id, 'quiz');
    });

    test('no protection needed when there is enough time', () {
      final input = normalWeekFixture();
      final free = generateFreeTime(input);
      final essay = input.tasks.firstWhere((t) => t.id == 'essay');
      final next = protectDeadlines(
        pick: essay,
        candidates: input.tasks,
        need: {'essay': 120, 'lab-report': 90},
        freeTime: free,
        prefs: const StudyPreferences(),
      );
      expect(next.id, 'essay');
    });

    test('deadline after the horizon is not a missed deadline', () {
      final later = task(
        'thesis',
        deadline: dayAt(20, 12),
        remainingMinutes: 60,
      );
      expect(isOverdue(later, fixtureNow), isFalse);
      expect(scoreTask(later, now: fixtureNow, usableMinutes: 240).urgency, 15);

      final due = task('due', deadline: fixtureNow, remainingMinutes: 60);
      expect(isOverdue(due, fixtureNow), isFalse); // equal is not overdue
      expect(
        isOverdue(due, fixtureNow.add(const Duration(minutes: 1))),
        isTrue,
      );
    });

    test('explanation names the deadline, priority and difficulty', () {
      final c = quizVsProject();
      final quiz = scoreTask(c.quiz, now: fixtureNow, usableMinutes: 100);
      expect(
        explainScore(quiz, fixtureNow),
        'Due in 25 h, low priority, medium course, needs 90% of your free time',
      );
    });
  });

  group('D-045 minimum break across availability intervals', () {
    PlanInput split(
      List<MinuteRange> today, {
      int breakMinutes = 10,
      int remaining = 120,
      List<MinuteRange> tomorrow = const [],
      List<StudySession> pinned = const [],
      List<StudySession> ongoing = const [],
    }) => PlanInput(
      now: DateTime.utc(2026, 12, 7, 9, 55), // 10:00 minus the review time
      timeZone: 'Africa/Cairo',
      tasks: [
        task(
          'essay',
          deadline: DateTime.utc(2026, 12, 8, 23),
          remainingMinutes: remaining,
        ),
      ],
      weekly: WeeklyAvailability({1: today, 2: tomorrow}),
      prefs: StudyPreferences(sessionMinutes: 30, breakMinutes: breakMinutes),
      pinned: pinned,
      ongoing: ongoing,
    );

    List<List<int>> minutes(PlanResult result) => [
      for (final s in result.sessions)
        [
          minuteOfDay(s.slot.start),
          exclusiveEndMinute(LocalDate.fromDateTime(s.slot.start), s.slot.end)!,
        ],
    ];

    test('MF-01 five-minute gap counts toward the ten-minute break', () {
      final result = engine.generatePlan(
        split([MinuteRange(600, 630), MinuteRange(635, 665)]),
      );
      expect(minutes(result), [
        [600, 630],
        [640, 665],
      ]);
      expect(result.warnings.single.missingMinutes, 65);
    });
    test('gap equal to required break is not extended', () {
      expect(
        minutes(
          engine.generatePlan(
            split([MinuteRange(600, 630), MinuteRange(640, 670)]),
          ),
        ),
        [
          [600, 630],
          [640, 670],
        ],
      );
    });
    test('gap greater than required break is not extended', () {
      expect(
        minutes(
          engine.generatePlan(
            split([MinuteRange(600, 630), MinuteRange(645, 675)]),
          ),
        ),
        [
          [600, 630],
          [645, 675],
        ],
      );
    });
    test(
      'break spans multiple tiny intervals then preserves later capacity',
      () {
        expect(
          minutes(
            engine.generatePlan(
              split([
                MinuteRange(600, 630),
                MinuteRange(633, 636),
                MinuteRange(638, 665),
                MinuteRange(669, 700),
              ]),
            ),
          ),
          [
            [600, 630],
            [640, 665],
            [675, 700],
          ],
        );
      },
    );
    test('zero break preserves full split availability', () {
      expect(
        minutes(
          engine.generatePlan(
            split([
              MinuteRange(600, 630),
              MinuteRange(635, 665),
            ], breakMinutes: 0),
          ),
        ),
        [
          [600, 630],
          [635, 665],
        ],
      );
    });
    test(
      'fully consumed later interval reports shortage, no invalid session',
      () {
        final result = engine.generatePlan(
          split([MinuteRange(600, 630), MinuteRange(635, 639)], remaining: 60),
        );
        expect(minutes(result), [
          [600, 630],
        ]);
        expect(result.warnings.single.type, PlanWarningType.shortage);
        expect(result.warnings.single.missingMinutes, 30);
      },
    );
    test('same interval still reserves the ten-minute break', () {
      expect(
        minutes(
          engine.generatePlan(split([MinuteRange(600, 700)], remaining: 70)),
        ),
        [
          [600, 630],
          [640, 670],
          [680, 690],
        ],
      );
    });
    test('exclusive midnight endpoint does not reserve next day capacity', () {
      final result = engine.generatePlan(
        split(
          [MinuteRange(1410, 1440)],
          tomorrow: [MinuteRange(0, 30)],
          remaining: 60,
        ),
      );
      expect(minutes(result), [
        [1410, 1440],
        [0, 30],
      ]);
      expect(result.sessions.first.slot.end, DateTime.utc(2026, 12, 8));
      expect(result.sessions.last.slot.start, DateTime.utc(2026, 12, 8));
      expect(result.warnings, isEmpty);
    });
    test('valid fixed pin reserves its break across split availability', () {
      final pin = pinnedSession(
        'split-pin',
        startAt: DateTime.utc(2026, 12, 7, 10),
        minutes: 30,
      );
      final result = engine.generatePlan(
        split(
          [MinuteRange(600, 630), MinuteRange(635, 665)],
          remaining: 55,
          pinned: [pin],
        ),
      );
      expect(minutes(result), [
        [600, 630],
        [640, 665],
      ]);
      expect(result.sessions.first.isPinned, isTrue);
      expect(result.warnings, isEmpty);
    });
    test(
      'ongoing fixed session still reserves break on later availability',
      () {
        final running = StudySession(
          id: 'running',
          taskId: 'essay',
          courseId: 'course-a',
          startAt: DateTime.utc(2026, 12, 7, 9, 50),
          endAt: DateTime.utc(2026, 12, 7, 10, 20),
          plannedMinutes: 30,
          status: SessionStatus.planned,
          isPinned: false,
          planRevision: 1,
        );
        final result = engine.generatePlan(
          split(
            [MinuteRange(600, 625), MinuteRange(627, 660)],
            remaining: 60,
            ongoing: [running],
          ),
        );
        expect(minutes(result), [
          [630, 660],
        ]);
        expect(result.warnings, isEmpty);
      },
    );
    test(
      'deadline protection simulation accounts for split-interval breaks',
      () {
        final early = task(
          'early',
          deadline: DateTime.utc(2026, 12, 7, 11, 5),
          remainingMinutes: 30,
        );
        final later = task(
          'later',
          deadline: DateTime.utc(2026, 12, 7, 12),
          remainingMinutes: 30,
        );
        const prefs = StudyPreferences(sessionMinutes: 30, breakMinutes: 10);
        final free = [
          DayFreeTime(
            date: LocalDate(2026, 12, 7),
            slots: [MinuteRange(600, 630), MinuteRange(635, 665)],
            capacityMinutes: 60,
          ),
        ];
        expect(
          protectDeadlines(
            pick: later,
            candidates: [early, later],
            need: {'early': 30, 'later': 30},
            freeTime: free,
            prefs: prefs,
          ).id,
          'early',
        );
      },
    );
  });

  group('Plan generator (SF-019)', () {
    test('TC-08 end to end: quiz fully planned today', () {
      final r = engine.generatePlan(imminentDeadlineFixture());
      final quiz = r.sessions.where((s) => s.taskId == 'quiz').toList();

      expect(plannedMinutes(r, 'quiz'), 90);
      expect(quiz.every((s) => s.slot.end.isBefore(dayAt(1, 0))), isTrue);
      expect(warningTypes(r, 'quiz'), isEmpty);
    });

    test('same input and clock ⇒ same plan', () {
      String describe(PlanResult r) => r.sessions
          .map((s) => '${s.taskId} ${s.slot.start} ${s.slot.end}')
          .join('\n');
      expect(
        describe(engine.generatePlan(imminentDeadlineFixture())),
        describe(engine.generatePlan(imminentDeadlineFixture())),
      );
    });
  });
}
