/// Test data for the planner.
library;

import 'package:studyflow/features/planner/domain/planner_input.dart';
import 'package:studyflow/features/planner/domain/time_slot.dart';
import 'package:studyflow/models/study_session.dart';

/// Monday 7 December 2026, 09:00.
final DateTime fixtureNow = DateTime(2026, 12, 7, 9);

/// A time some days after the fixture day.
DateTime dayAt(int daysFromToday, int hour, [int minute = 0]) =>
    DateTime(2026, 12, 7 + daysFromToday, hour, minute);

/// Free from 17:00 to 21:00 every day.
final WeeklyAvailability eveningsEveryDay = WeeklyAvailability({
  for (var day = 1; day <= 7; day++) day: [MinuteRange(1020, 1260)],
});

/// Makes a test task.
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

/// Makes a pinned test session.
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

/// TC-01: enough free time.
PlanInput normalWeekFixture() => PlanInput(
  now: fixtureNow,
  timeZone: 'Africa/Cairo',
  weekly: eveningsEveryDay,
  tasks: [
    task('essay', deadline: dayAt(4, 23, 59), remainingMinutes: 120),
    task('lab-report', deadline: dayAt(5, 12), remainingMinutes: 90),
  ],
);

/// TC-03: not enough time before the deadline.
PlanInput shortageFixture() => PlanInput(
  now: fixtureNow,
  timeZone: 'Africa/Cairo',
  weekly: WeeklyAvailability({
    for (var day = 1; day <= 7; day++) day: [MinuteRange(1080, 1140)],
  }),
  tasks: [task('big-project', deadline: dayAt(2, 12), remainingMinutes: 600)],
);

/// TC-08: a quiz tomorrow and a bigger project later.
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

/// TC-11 and TC-18: one valid pin and two invalid pins.
PlanInput pinnedFixture() => PlanInput(
  now: fixtureNow,
  timeZone: 'Africa/Cairo',
  weekly: eveningsEveryDay,
  classes: [
    ClassSlot(id: 'lecture-wed', dayOfWeek: 3, time: MinuteRange(1020, 1080)),
  ],
  tasks: [task('essay', deadline: dayAt(4, 23, 59), remainingMinutes: 120)],
  pinned: [
    pinnedSession('pin-valid', startAt: dayAt(1, 17), minutes: 50),
    pinnedSession('pin-past', startAt: dayAt(0, 7), minutes: 50),
    pinnedSession('pin-class-clash', startAt: dayAt(2, 17, 30), minutes: 50),
  ],
);
