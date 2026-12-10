// Engine regression tests TC-01 … TC-18 (docs/SCHEDULING_ENGINE.md).
//
// Tests still marked `skip:` belong to a later task and are NOT passes.
// SF-017 (free time + conflict validation) turned on TC-02/04/06/09/18.
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/planner/domain/engine/conflict_validator.dart';
import 'package:studyflow/features/planner/domain/engine/time_slot_generator.dart';
import 'package:studyflow/features/planner/domain/planner_input.dart';
import 'package:studyflow/features/planner/domain/time_slot.dart';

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

void main() {
  group('Planner engine regression', () {
    test(
      'TC-01 normal week with enough free time (normalWeekFixture)',
      () {},
      skip: _notYet('SF-019'),
    );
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
    test(
      'TC-03 partial shortage ⇒ partial allocation + warning (shortageFixture)',
      () {},
      skip: _notYet('SF-019'),
    );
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
    test(
      'TC-05 65 min with 50-min sessions ⇒ 50 + 15',
      () {},
      skip: _notYet('SF-019'),
    );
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
    test(
      'TC-08 imminent deadline protection (imminentDeadlineFixture)',
      () {},
      skip: _notYet('SF-018'),
    );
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
    test('TC-10 completed task not scheduled', () {}, skip: _notYet('SF-019'));
    test(
      'TC-11 invalid/oversized pins flagged, total ≤ remaining (pinnedFixture)',
      () {},
      skip: _notYet('SF-019'),
    );
    test(
      'TC-12 rejecting a proposal keeps the current plan',
      () {},
      skip: _notYet('SF-025'),
    );
    test(
      'TC-13 timer finish recorded twice ⇒ one log',
      () {},
      skip: _notYet('SF-027 / SF-026'),
    );
    test(
      'TC-14 overdue boundary at the exact deadline',
      () {},
      skip: _notYet('SF-019, needs decision D-P03'),
    );
    test(
      'TC-15 remaining 0 but incomplete ⇒ prompt, not scheduled',
      () {},
      skip: _notYet('SF-019'),
    );
    test(
      'TC-16 stale proposal ⇒ acceptance rejected',
      () {},
      skip: _notYet('SF-024'),
    );
    test(
      'TC-17 deadline beyond 7 days ⇒ backlog note',
      () {},
      skip: _notYet('SF-019'),
    );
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

    test('time already gone today is not free', () {
      expect(freeOn(evenings(now: dayAt(0, 18, 30)), 0), ['18:30–21:00']);
      // A partly-gone minute counts as gone.
      final withSeconds = DateTime(2026, 12, 7, 18, 30, 20);
      expect(freeOn(evenings(now: withSeconds), 0), ['18:31–21:00']);
      expect(freeOn(evenings(now: dayAt(0, 18, 30)), 1), ['17:00–21:00']);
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
}
