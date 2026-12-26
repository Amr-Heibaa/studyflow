import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/planner/data/planner_profile_time.dart';
import 'package:studyflow/features/planner/domain/engine/conflict_validator.dart';
import 'package:studyflow/features/planner/domain/engine/scheduling_engine.dart';
import 'package:studyflow/features/planner/domain/planner_input.dart';
import 'package:studyflow/features/planner/domain/time_slot.dart';
import 'package:studyflow/models/study_session.dart';

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  test('profile-zone wall-clock plan and exclusive midnight endpoint', () {
    final now = profileWallTime(DateTime.utc(2026, 12, 14, 21), 'Africa/Cairo');
    expect(now, DateTime.utc(2026, 12, 14, 23));
    final task = PlanTask(
      id: 't',
      courseId: 'c',
      title: 'Revision',
      deadline: DateTime.utc(2026, 12, 15),
      remainingMinutes: 30,
      priority: PlanLevel.high,
      difficulty: PlanLevel.medium,
    );
    final input = PlanInput(
      now: now,
      timeZone: 'Africa/Cairo',
      tasks: [task],
      weekly: WeeklyAvailability({
        DateTime.monday: [MinuteRange(1410, 1440)],
      }),
    );
    final result = const SchedulingEngine().generatePlan(input);
    final slot = result.sessions.single.slot;
    expect(slot.start, DateTime.utc(2026, 12, 14, 23, 30));
    expect(slot.end, DateTime.utc(2026, 12, 15));
    expect(validateSession(input, task: task, slot: slot), isEmpty);
    final actual = resolveProfileSlot(slot, input.timeZone);
    expect(actual.start, DateTime.utc(2026, 12, 14, 21, 30));
    expect(actual.end, DateTime.utc(2026, 12, 14, 22));
    final pin = StudySession(
      id: 'pin',
      taskId: 't',
      courseId: 'c',
      startAt: slot.start,
      endAt: slot.end,
      plannedMinutes: 30,
      status: SessionStatus.planned,
      isPinned: true,
      planRevision: 1,
    );
    final withPin = const SchedulingEngine().generatePlan(
      PlanInput(
        now: now,
        timeZone: input.timeZone,
        tasks: [task],
        weekly: input.weekly,
        pinned: [pin],
      ),
    );
    expect(withPin.sessions.single.isPinned, isTrue);
    expect(
      validateSession(
        input,
        task: task,
        slot: TimeSlot(slot.start, slot.end.add(const Duration(minutes: 1))),
      ),
      isNotEmpty,
    );
  });

  test('DST gaps, repeated hours and elapsed-duration changes fail closed', () {
    const zone = 'America/New_York';
    expect(
      () => profileInstant(DateTime.utc(2026, 3, 8, 2, 30), zone),
      throwsA(isA<NonexistentLocalTimeException>()),
    );
    expect(
      () => profileInstant(DateTime.utc(2026, 11, 1, 1, 30), zone),
      throwsA(isA<AmbiguousLocalTimeException>()),
    );
    expect(
      () => resolveProfileSlot(
        TimeSlot(
          DateTime.utc(2026, 3, 8, 1, 30),
          DateTime.utc(2026, 3, 8, 3, 30),
        ),
        zone,
      ),
      throwsFormatException,
    );
    final safe = resolveProfileSlot(
      TimeSlot(DateTime.utc(2026, 3, 8, 3, 30), DateTime.utc(2026, 3, 8, 4)),
      zone,
    );
    expect(safe.start, DateTime.utc(2026, 3, 8, 7, 30));
    expect(safe.end.difference(safe.start), const Duration(minutes: 30));
    expect(
      profileDayBoundary(LocalDate(2026, 3, 8), zone),
      DateTime.utc(2026, 3, 8, 5),
    );
    expect(
      profileDayBoundary(LocalDate(2026, 3, 9), zone),
      DateTime.utc(2026, 3, 9, 4),
    );
  });
}
