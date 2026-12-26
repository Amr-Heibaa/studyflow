/// The rolling 7-day study plan generator (SF-019).
///
/// Follows docs/SCHEDULING_ENGINE.md → "Allocation loop". Returns a
/// proposal only: nothing is written anywhere.
/// Pure Dart: no Flutter, Firebase, I/O or `DateTime.now()`.
library;

import '../../../../models/study_session.dart';
import '../plan_result.dart';
import '../planner_engine.dart';
import '../planner_input.dart';
import '../time_slot.dart';
import 'conflict_validator.dart';
import 'deadline_protector.dart';
import 'priority_calculator.dart';
import 'time_slot_generator.dart';

class SchedulingEngine implements PlannerEngine {
  const SchedulingEngine();

  @override
  PlanResult generatePlan(PlanInput input) {
    final sessions = <ProposedSession>[];
    final warnings = <PlanWarning>[];
    final explanations = <String, String>{};

    // 1. Tasks that cannot be planned.
    final tasks = <PlanTask>[];
    for (final task in input.tasks) {
      if (isOverdue(task, input.now)) {
        warnings.add(
          PlanWarning(
            type: PlanWarningType.overdue,
            taskId: task.id,
            message:
                '"${task.title}" is past its deadline. Change the deadline '
                'or mark it complete.',
          ),
        );
      } else if (task.remainingMinutes == 0) {
        warnings.add(
          PlanWarning(
            type: PlanWarningType.zeroRemaining,
            taskId: task.id,
            message:
                '"${task.title}" has no study time left. Mark it complete '
                'or update the estimate.',
          ),
        );
      } else {
        tasks.add(task);
      }
    }

    // 2. Keep valid pinned sessions, report the others.
    final validPins = <StudySession>[];
    for (final pin in input.pinned) {
      final task = tasks.where((t) => t.id == pin.taskId).firstOrNull;
      final reasons = task == null
          ? ['Its task is no longer active.']
          : validateSession(
              input,
              task: task,
              slot: TimeSlot(pin.startAt, pin.endAt),
              otherSessions: [...input.ongoing, ...validPins],
            );
      if (reasons.isEmpty) {
        validPins.add(pin);
        sessions.add(
          ProposedSession(
            taskId: pin.taskId,
            courseId: pin.courseId,
            slot: TimeSlot(pin.startAt, pin.endAt),
            isPinned: true,
          ),
        );
      } else {
        warnings.add(
          PlanWarning(
            type: PlanWarningType.invalidPin,
            taskId: pin.taskId,
            sessionId: pin.id,
            message:
                'A pinned session cannot be kept: ${reasons.join(' ')} '
                'Move it, shorten it or remove it.',
          ),
        );
      }
    }

    // 3. Minutes still to plan, never more than remaining.
    final need = {
      for (final t in tasks)
        t.id:
            t.remainingMinutes -
            [...input.ongoing, ...validPins]
                .where((p) => p.taskId == t.id)
                .fold<int>(0, (sum, p) => sum + p.plannedMinutes),
    };

    // 4. Free time around valid pins and immutable ongoing sessions.
    final days = [
      for (final day in generateFreeTime(_withPins(input, validPins)))
        (
          date: day.date,
          slots: [
            for (final s in day.slots) [s.startMinute, s.endMinute],
          ],
          cap: [day.capacityMinutes],
        ),
    ];
    List<DayFreeTime> currentFree() => [
      for (final d in days)
        DayFreeTime(
          date: d.date,
          slots: [
            for (final s in d.slots)
              if (s[1] > s[0]) MinuteRange(s[0], s[1]),
          ],
          capacityMinutes: d.cap[0],
        ),
    ];

    // 5. Allocation loop: one session per round.
    final unusable = <String>{};
    while (true) {
      final candidates = [
        for (final t in tasks)
          if (need[t.id]! > 0 && !unusable.contains(t.id)) t,
      ];
      if (candidates.isEmpty) break;

      final free = currentFree();
      final scores = [
        for (final t in candidates)
          scoreTask(
            t,
            now: input.now,
            usableMinutes: usableMinutesBefore(free, t.deadline),
          ),
      ]..sort(compareScores);
      final top = scores.first;
      final pick = protectDeadlines(
        pick: top.task,
        candidates: candidates,
        need: need,
        freeTime: free,
        prefs: input.prefs,
      );

      final placed = _placeEarliest(days, pick, need[pick.id]!, input.prefs);
      if (placed == null) {
        unusable.add(pick.id); // no time left before its deadline
        continue;
      }
      sessions.add(
        ProposedSession(taskId: pick.id, courseId: pick.courseId, slot: placed),
      );
      need[pick.id] =
          need[pick.id]! - placed.end.difference(placed.start).inMinutes;
      explanations.putIfAbsent(
        pick.id,
        () => pick.id == top.task.id
            ? explainScore(top, input.now)
            : '${explainScore(scores.firstWhere((s) => s.task.id == pick.id), input.now)}; '
                  'planned first to protect its earlier deadline',
      );
    }

    // 6. Work that did not fit.
    final horizonEnd = LocalDate.fromDateTime(input.now)
        .addDays(PlanInput.horizonDays)
        .midnightLike(input.now);
    for (final t in tasks) {
      final missing = need[t.id]!;
      if (missing <= 0) continue;
      final inHorizon = t.deadline.isBefore(horizonEnd);
      warnings.add(
        PlanWarning(
          type: inHorizon ? PlanWarningType.shortage : PlanWarningType.backlog,
          taskId: t.id,
          missingMinutes: missing,
          message: inHorizon
              ? 'Not enough free time for "${t.title}" before its deadline: '
                    '$missing min could not be planned. Add study time or '
                    'change the deadline.'
              : '$missing min of "${t.title}" will be planned after this '
                    'week (deadline later).',
        ),
      );
    }

    sessions.sort((a, b) => a.slot.start.compareTo(b.slot.start));
    return PlanResult(
      sessions: sessions,
      warnings: warnings,
      explanations: explanations,
    );
  }
}

/// [input] with its pinned sessions replaced by [pins].
PlanInput _withPins(PlanInput input, List<StudySession> pins) => PlanInput(
  now: input.now,
  timeZone: input.timeZone,
  tasks: input.tasks,
  classes: input.classes,
  weekly: input.weekly,
  overrides: input.overrides,
  pinned: pins,
  ongoing: input.ongoing,
  logsToday: input.logsToday,
  prefs: input.prefs,
);

/// Reserves the earliest free time for one session of [task] that ends by
/// its deadline. Returns the session time, or null if nothing fits.
TimeSlot? _placeEarliest(
  List<({LocalDate date, List<List<int>> slots, List<int> cap})> days,
  PlanTask task,
  int need,
  StudyPreferences prefs,
) {
  for (final day in days) {
    final dayStart = day.date.midnightLike(task.deadline);
    if (!task.deadline.isAfter(dayStart)) return null;
    if (day.cap[0] <= 0) continue;
    final cutoff =
        task.deadline.isBefore(day.date.addDays(1).midnightLike(task.deadline))
        ? minuteOfDay(task.deadline)
        : 1440;
    for (final slot in day.slots) {
      final end = slot[1] < cutoff ? slot[1] : cutoff;
      var dur = end - slot[0];
      if (dur <= 0) continue;
      for (final limit in [prefs.sessionMinutes, need, day.cap[0]]) {
        if (dur > limit) dur = limit;
      }
      final start = slot[0];
      // Reserve through the break across same-day free intervals (D-045).
      final used = start + dur + prefs.breakMinutes;
      reserveUntil(day.slots, used);
      day.cap[0] -= dur;
      return TimeSlot(
        dayStart.add(Duration(minutes: start)),
        dayStart.add(Duration(minutes: start + dur)),
      );
    }
  }
  return null;
}
