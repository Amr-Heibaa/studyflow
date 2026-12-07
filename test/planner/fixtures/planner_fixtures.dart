/// Deterministic planner fixtures (SF-005).
///
/// TEST DATA ONLY — not demo data and never shown to students.
/// Everything is built from one fixed instant, [fixtureNow], so results are
/// the same on every machine and every run.
library;

import 'package:studyflow/features/planner/domain/planner_input.dart';
import 'package:studyflow/features/planner/domain/time_slot.dart';
import 'package:studyflow/models/study_session.dart';

/// Monday 7 December 2026, 09:00 local time.
final DateTime fixtureNow = DateTime(2026, 12, 7, 9);

/// `fixtureNow`'s date shifted by [daysFromToday], at [hour]:[minute].
DateTime dayAt(int daysFromToday, int hour, [int minute = 0]) =>
    DateTime(2026, 12, 7 + daysFromToday, hour, minute);

/// 17:00–21:00 every day of the week (240 min/day).
final WeeklyAvailability eveningsEveryDay = WeeklyAvailability({
  for (var day = 1; day <= 7; day++) day: const [MinuteRange(1020, 1260)],
});

PlanTask task(
  String id, {
  required DateTime deadline,
  required int remainingMinutes,
  PlanLevel priority = PlanLevel.medium,
  PlanLevel difficulty = PlanLevel.medium,
}) => PlanTask(
  id: id,
  courseId: 'course-a',
  title: 'Fixture task $id',
  deadline: deadline,
  remainingMinutes: remainingMinutes,
  priority: priority,
  difficulty: difficulty,
);

StudySession pinnedSession(
  String id, {
  required DateTime startAt,
  required int minutes,
}) => StudySession(
  id: id,
  taskId: 'essay',
  courseId: 'course-a',
  startAt: startAt,
  endAt: startAt.add(Duration(minutes: minutes)),
  plannedMinutes: minutes,
  status: SessionStatus.planned,
  isPinned: true,
  planRevision: 1,
);

/// TC-01: enough free time for everything.
PlanInput normalWeekFixture() => PlanInput(
  now: fixtureNow,
  timeZone: 'Africa/Cairo',
  weekly: eveningsEveryDay,
  tasks: [
    task('essay', deadline: dayAt(4, 23, 59), remainingMinutes: 120),
    task('lab-report', deadline: dayAt(5, 12), remainingMinutes: 90),
  ],
);

/// TC-03: 600 minutes needed before day 2 at 12:00, but only
/// 18:00–19:00 is free each day (≈120 minutes before the deadline).
PlanInput shortageFixture() => PlanInput(
  now: fixtureNow,
  timeZone: 'Africa/Cairo',
  weekly: WeeklyAvailability({
    for (var day = 1; day <= 7; day++) day: const [MinuteRange(1080, 1140)],
  }),
  tasks: [task('big-project', deadline: dayAt(2, 12), remainingMinutes: 600)],
);

/// TC-08: 90-min quiz due tomorrow 10:00 with no free time tomorrow, plus a
/// later project with a higher student priority. Quiz must be done today.
PlanInput imminentDeadlineFixture() => PlanInput(
  now: fixtureNow,
  timeZone: 'Africa/Cairo',
  weekly: eveningsEveryDay,
  overrides: {LocalDate(2026, 12, 8): const DateOverride(availableSlots: [])},
  tasks: [
    task(
      'quiz',
      deadline: dayAt(1, 10),
      remainingMinutes: 90,
      priority: PlanLevel.low,
    ),
    task(
      'project',
      deadline: dayAt(5, 23, 59),
      remainingMinutes: 300,
      priority: PlanLevel.high,
      difficulty: PlanLevel.high,
    ),
  ],
);

/// TC-11 / TC-18: one valid pin tomorrow 17:00–17:50, one pin already in the
/// past (today 07:00) and one pin overlapping a Wednesday lecture.
PlanInput pinnedFixture() => PlanInput(
  now: fixtureNow,
  timeZone: 'Africa/Cairo',
  weekly: eveningsEveryDay,
  classes: const [
    ClassSlot(id: 'lecture-wed', dayOfWeek: 3, time: MinuteRange(1020, 1080)),
  ],
  tasks: [task('essay', deadline: dayAt(4, 23, 59), remainingMinutes: 120)],
  pinned: [
    pinnedSession('pin-valid', startAt: dayAt(1, 17), minutes: 50),
    pinnedSession('pin-past', startAt: dayAt(0, 7), minutes: 50),
    pinnedSession('pin-class-clash', startAt: dayAt(2, 17, 30), minutes: 50),
  ],
);
