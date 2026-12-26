import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/planner/data/planner_profile_time.dart';
import 'package:studyflow/features/planner/data/planner_snapshot.dart';
import 'package:studyflow/features/planner/domain/engine/scheduling_engine.dart';
import 'package:studyflow/features/planner/domain/plan_result.dart';
import 'package:studyflow/features/planner/domain/planner_repository.dart';
import 'package:studyflow/features/planner/domain/time_slot.dart';
import 'package:studyflow/features/planner/presentation/planner_availability_input.dart';
import 'package:studyflow/features/planner/presentation/planner_class_input.dart';
import 'package:studyflow/models/models.dart';

void main() {
  setUpAll(TimeZoneBootstrap.initialize);
  final now = DateTime.utc(2026, 12, 14, 8);
  final stamp = DateTime.utc(2026, 1, 1);
  final course = Course(
    id: 'course',
    name: 'Course',
    difficulty: CourseDifficulty.medium,
    color: '#635BDB',
    isArchived: false,
    createdAt: stamp,
    updatedAt: stamp,
  );
  final archived = Course(
    id: 'archived',
    name: 'Archived',
    difficulty: CourseDifficulty.medium,
    color: '#635BDB',
    isArchived: true,
    archivedAt: stamp,
    createdAt: stamp,
    updatedAt: stamp,
  );
  final weekly = StudyAvailability(
    days: {
      for (var day = 1; day <= 7; day++) day: [MinuteRange(0, 1440)],
    },
    updatedAt: stamp,
  );

  PlannerSnapshot fixture({
    DateTime? at,
    String zone = 'Africa/Cairo',
    DateTime? deadline,
    List<StudySession> sessions = const [],
    List<TimetableClass> classes = const [],
    List<AvailabilityOverride> overrides = const [],
    int remainingMinutes = 240,
  }) {
    final current = at ?? now;
    return PlannerSnapshot(
      state: const PlannerState(
        planRevision: 1,
        inputRevision: 2,
        generatedFromInputRevision: 1,
      ),
      timeZone: zone,
      readDay: LocalDate.fromDateTime(profileWallTime(current, zone)),
      tasks: [
        AcademicTask(
          id: 'task',
          courseId: course.id,
          title: 'Task',
          type: AcademicTaskType.assignment,
          deadline: deadline ?? current.add(const Duration(days: 3)),
          priority: AcademicTaskPriority.high,
          estimatedMinutes: 240,
          remainingMinutes: remainingMinutes,
          status: AcademicTaskStatus.pending,
          source: AcademicTaskSource.manual,
          createdAt: stamp,
          updatedAt: stamp,
        ),
      ],
      courses: [course, archived],
      classes: classes,
      availability: weekly,
      overrides: overrides,
      settings: UserSettings.defaults(updatedAt: stamp),
      sessions: sessions,
      logs: const [],
    );
  }

  TimeSlot slot(int hour, [int minute = 0, int duration = 30]) {
    final start = DateTime.utc(2026, 12, 14, hour, minute);
    return TimeSlot(start, start.add(Duration(minutes: duration)));
  }

  ProposedSession proposed(TimeSlot time, {bool pin = false}) =>
      ProposedSession(
        taskId: 'task',
        courseId: 'course',
        slot: time,
        isPinned: pin,
      );
  StudySession session(
    String id,
    DateTime start, {
    bool pin = false,
    int minutes = 30,
  }) => StudySession(
    id: id,
    taskId: 'task',
    courseId: 'course',
    startAt: start,
    endAt: start.add(Duration(minutes: minutes)),
    plannedMinutes: minutes,
    status: SessionStatus.planned,
    isPinned: pin,
    planRevision: 1,
  );

  test('kept pin projects to profile wall time and preserves existing ID', () {
    final pin = session('pin', DateTime.utc(2026, 12, 14, 9), pin: true);
    final view = fixture(sessions: [pin]);
    expect(view.inputAt(now).pinned.single.startAt, slot(11).start);
    final accepted = view.validateProposal([
      proposed(slot(11), pin: true),
    ], now).single;
    expect(accepted.id, pin.id);
    expect(accepted.startAt, pin.startAt);
    expect(accepted.endAt, pin.endAt);
    expect(accepted.isPinned, isTrue);
    expect(accepted.planRevision, 2);
  });

  test(
    'duplicate, overlapping and duplicated pinned candidates are rejected',
    () {
      final pin = session('pin', DateTime.utc(2026, 12, 14, 9), pin: true);
      final view = fixture(sessions: [pin]);
      for (final candidates in [
        [proposed(slot(11)), proposed(slot(11))],
        [proposed(slot(11)), proposed(slot(11, 10))],
        [proposed(slot(11), pin: true), proposed(slot(11), pin: true)],
      ]) {
        expect(
          () => view.validateProposal(candidates, now),
          throwsA(isA<StaleProposalException>()),
        );
      }
    },
  );

  test('a generated plan can still be accepted 5 minutes later', () {
    final at = now.add(const Duration(seconds: 20));
    final view = fixture(at: at);
    final plan = const SchedulingEngine().generatePlan(view.inputAt(at));
    final later = at.add(const Duration(minutes: 5));
    expect(view.validateProposal(plan.sessions, later), isNotEmpty);
  });

  test(
    'accepting after the first session started is refused with a reason',
    () {
      final at = now.add(const Duration(seconds: 20));
      final view = fixture(at: at);
      final plan = const SchedulingEngine().generatePlan(view.inputAt(at));
      final later = at.add(const Duration(minutes: 6));
      expect(
        () => view.validateProposal(plan.sessions, later),
        throwsA(
          isA<StaleProposalException>().having(
            (e) => e.message,
            'message',
            contains('already passed'),
          ),
        ),
      );
    },
  );

  test(
    'a session that starts during the review makes the proposal invalid',
    () {
      final at = now.add(const Duration(seconds: 20));
      final view = fixture(
        at: at,
        sessions: [session('existing', now.add(const Duration(minutes: 2)))],
      );
      final plan = const SchedulingEngine().generatePlan(view.inputAt(at));
      expect(
        view.validateProposal(
          plan.sessions,
          at.add(const Duration(minutes: 1)),
        ),
        isNotEmpty,
      );

      final later = at.add(const Duration(minutes: 3)); // It has started.
      expect(
        () => view.validateProposal(plan.sessions, later),
        throwsA(
          isA<StaleProposalException>().having(
            (e) => e.message,
            'message',
            contains('session in your current plan has already started'),
          ),
        ),
      );
      final again = const SchedulingEngine().generatePlan(view.inputAt(later));
      expect(view.validateProposal(again.sessions, later), isNotEmpty);
    },
  );

  test('validateProposal refuses overlap with ongoing session', () {
    final ongoing = session(
      'ongoing',
      now.subtract(const Duration(minutes: 15)),
    );
    final view = fixture(sessions: [ongoing]);
    expect(
      () => view.validateProposal([proposed(slot(10, 5))], now),
      throwsA(isA<StaleProposalException>()),
    );
  });

  test('replanning reserves ongoing workload, daily capacity and breaks without emitting it', () {
    final ongoing = session(
      'ongoing',
      now.subtract(const Duration(minutes: 15)),
    );
    final validPin = session(
      'valid-pin',
      DateTime.utc(2026, 12, 14, 12),
      pin: true,
    );
    final view = fixture(sessions: [ongoing, validPin]);
    final input = view.inputAt(now);
    expect(input.ongoing.single.id, ongoing.id);
    final result = const SchedulingEngine().generatePlan(input);
    final accepted = view.validateProposal(result.sessions, now);
    expect(accepted.any((s) => s.id == ongoing.id), isFalse);
    expect(accepted.any((s) => s.id == validPin.id), isTrue);
    expect(
      accepted.every(
        (s) =>
            !s.startAt.isBefore(ongoing.endAt.add(const Duration(minutes: 10))),
      ),
      isTrue,
    );
    expect(accepted.fold<int>(0, (sum, s) => sum + s.plannedMinutes), 210);
    expect(view.tasks.single.remainingMinutes, 240);
  });

  test('ongoing session spanning profile midnight blocks next-day portion and break', () {
    final at = DateTime.utc(2026, 12, 14, 22, 5); // Cairo 00:05 next day
    final ongoing = session(
      'ongoing-midnight',
      at.subtract(const Duration(minutes: 15)),
    );
    final view = fixture(at: at, sessions: [ongoing]);
    final plan = const SchedulingEngine().generatePlan(view.inputAt(at));
    final accepted = view.validateProposal(plan.sessions, at);
    expect(accepted, isNotEmpty);
    expect(
      accepted.every(
        (s) =>
            !s.startAt.isBefore(ongoing.endAt.add(const Duration(minutes: 10))),
      ),
      isTrue,
    );
  });

  test('past and post-deadline candidates are rejected', () {
    final view = fixture(deadline: now.add(const Duration(hours: 1)));
    expect(
      () => view.validateProposal([proposed(slot(9, 45))], now),
      throwsA(isA<StaleProposalException>()),
    );
    expect(
      () => view.validateProposal([proposed(slot(10, 45))], now),
      throwsA(isA<StaleProposalException>()),
    );
  });

  test('move preserves session identity, UTC duration and existing pin; wrong duration fails', () {
    final original = session('move', DateTime.utc(2026, 12, 14, 9), pin: true);
    final view = fixture(sessions: [original]);
    final moved = view.validateMove(original.id, slot(13), now);
    expect(moved.id, original.id);
    expect(moved.isPinned, original.isPinned);
    expect(moved.planRevision, original.planRevision);
    expect(moved.plannedMinutes, 30);
    expect(moved.startAt, DateTime.utc(2026, 12, 14, 11));
    expect(
      () => view.validateMove(original.id, slot(13, 0, 45), now),
      throwsA(isA<InvalidMoveException>()),
    );
  });

  test('SFP-49 moving an unpinned session pins it and replanning keeps it', () {
    final original = session('move', DateTime.utc(2026, 12, 14, 9));
    final view = fixture(sessions: [original]);
    expect(original.isPinned, isFalse);
    final moved = view.validateMove(original.id, slot(13), now);
    expect(moved.isPinned, isTrue);
    expect(moved.id, original.id);
    expect(moved.plannedMinutes, original.plannedMinutes);
    expect(moved.planRevision, original.planRevision);
    expect(moved.startAt, DateTime.utc(2026, 12, 14, 11));
    expect(moved.endAt, DateTime.utc(2026, 12, 14, 11, 30));
    final afterMove = fixture(sessions: [moved]);
    final result = const SchedulingEngine().generatePlan(
      afterMove.inputAt(now),
    );
    final kept = result.sessions.where((s) => s.isPinned).single;
    expect(kept.slot.start, slot(13).start);
    expect(kept.slot.end, slot(13).end);
    final accepted = afterMove
        .validateProposal(result.sessions, now)
        .singleWhere((s) => s.id == moved.id);
    expect(accepted.startAt, moved.startAt);
    expect(accepted.endAt, moved.endAt);
    expect(accepted.isPinned, isTrue);
  });

  test('ambiguous DST pin warns and cannot be accepted or moved into repeated hour', () {
    final at = DateTime.utc(2026, 11, 1, 4);
    final pin = session('dst', DateTime.utc(2026, 11, 1, 5, 15), pin: true);
    final view = fixture(at: at, zone: 'America/New_York', sessions: [pin]);
    expect(view.inputAt(at).pinned, isEmpty);
    expect(view.unprojectablePinWarnings(at).single.sessionId, pin.id);
    final repeated = TimeSlot(
      DateTime.utc(2026, 11, 1, 1, 15),
      DateTime.utc(2026, 11, 1, 1, 45),
    );
    expect(
      () => view.validateProposal([proposed(repeated)], at),
      throwsA(isA<AmbiguousLocalTimeException>()),
    );
    expect(
      () => view.validateMove(pin.id, repeated, at),
      throwsA(isA<AmbiguousLocalTimeException>()),
    );
  });

  test('snapshot read-day guard rejects rollover', () {
    final view = fixture();
    expect(
      () => view.inputAt(now.add(const Duration(days: 1))),
      throwsA(isA<StaleProposalException>()),
    );
  });

  test(
    'repository mappings match existing SF-014/SF-015 presentation mappers',
    () {
      TimetableClass makeClass(String id, String courseId) => TimetableClass(
        id: id,
        courseId: courseId,
        type: TimetableClassType.lecture,
        dayOfWeek: 1,
        startMinute: 540,
        endMinute: 600,
        createdAt: stamp,
        updatedAt: stamp,
      );
      final classRows = [
        makeClass('active', course.id),
        makeClass('archived', archived.id),
      ];
      final overrides = [
        AvailabilityOverride(
          localDate: LocalDate(2026, 12, 14),
          blockedSlots: [MinuteRange(720, 780)],
          updatedAt: stamp,
        ),
        AvailabilityOverride(
          localDate: LocalDate(2026, 12, 15),
          availableSlots: [],
          updatedAt: stamp,
        ),
        AvailabilityOverride(
          localDate: LocalDate(2026, 12, 16),
          availableSlots: [MinuteRange(540, 600)],
          updatedAt: stamp,
        ),
      ];
      final input = fixture(
        classes: classRows,
        overrides: overrides,
      ).inputAt(now);
      expect(input.weekly.days, toWeeklyAvailability(weekly).days);
      final expectedOverrides = toDateOverrides(overrides);
      expect(input.overrides.keys, unorderedEquals(expectedOverrides.keys));
      for (final date in expectedOverrides.keys) {
        expect(
          input.overrides[date]!.availableSlots,
          expectedOverrides[date]!.availableSlots,
        );
        expect(
          input.overrides[date]!.blockedSlots,
          expectedOverrides[date]!.blockedSlots,
        );
      }
      final expectedClasses = toClassSlots([classRows.first]);
      expect(
        input.classes.map((c) => (c.id, c.dayOfWeek, c.time)),
        expectedClasses.map((c) => (c.id, c.dayOfWeek, c.time)),
      );
    },
  );

  test('SF-026 names the accepted sessions that no longer fit, and why', () {
    final invalid = fixture(
      sessions: [
        session('past', now.subtract(const Duration(hours: 2))),
        session('class', DateTime.utc(2026, 12, 14, 10)),
        session('fits', DateTime.utc(2026, 12, 14, 12)),
      ],
      classes: [
        TimetableClass(
          id: 'new',
          courseId: course.id,
          dayOfWeek: DateTime.monday,
          startMinute: 720, // 12:00-13:00 Cairo
          endMinute: 780,
          type: TimetableClassType.lecture,
          createdAt: stamp,
          updatedAt: stamp,
        ),
      ],
    ).invalidSessions(now);
    expect(invalid, {'class': 'It overlaps one of your classes.'});
  });

  test('SF-026 flags only the sessions beyond the remaining work', () {
    final invalid = fixture(
      remainingMinutes: 60,
      sessions: [
        session('third', DateTime.utc(2026, 12, 14, 14)),
        session('first', DateTime.utc(2026, 12, 14, 10)),
        session('second', DateTime.utc(2026, 12, 14, 12)),
      ],
    ).invalidSessions(now);
    expect(invalid.keys, ['third']);
  });
}
