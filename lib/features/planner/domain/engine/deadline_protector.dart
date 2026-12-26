/// Deadline protection (SF-018).
///
/// Follows docs/SCHEDULING_ENGINE.md → "Deadline protection": before the
/// highest-score task gets a session, check that this does not take time an
/// earlier-deadline task needs. Greedy and deterministic; it does not claim
/// a globally optimal plan.
/// Pure Dart: no Flutter, Firebase, I/O or `DateTime.now()`.
library;

import '../planner_input.dart';
import '../time_slot.dart';
import 'time_slot_generator.dart';

/// Returns the task that should get the next session: [pick] (the
/// highest-score task), or an earlier-deadline task whose attainable minutes
/// would drop if [pick] went first.
///
/// [candidates] are the tasks that still need time (including [pick]);
/// [need] maps task ID → minutes still to plan.
PlanTask protectDeadlines({
  required PlanTask pick,
  required List<PlanTask> candidates,
  required Map<String, int> need,
  required List<DayFreeTime> freeTime,
  required StudyPreferences prefs,
}) {
  final edfOrder = [...candidates]..sort(_byDeadline);
  final earlier = edfOrder
      .where((t) => t.deadline.isBefore(pick.deadline))
      .toList();
  if (earlier.isEmpty) return pick;

  // 1. Reference: earliest-deadline-first over the current capacity.
  final reference = _attainable(_Capacity(freeTime), edfOrder, need, prefs);

  // 2. Simulate giving [pick] one session first, then EDF for the rest.
  final simulated = _Capacity(freeTime);
  final pickNeed = need[pick.id] ?? 0;
  final taken = simulated.take(
    pick.deadline,
    pickNeed < prefs.sessionMinutes ? pickNeed : prefs.sessionMinutes,
    prefs.breakMinutes,
  );
  final afterPick = {...need, pick.id: pickNeed - taken};
  final result = _attainable(simulated, edfOrder, afterPick, prefs);

  // 3. If an earlier deadline loses minutes, protect the earliest one that
  //    can still get time (partial allocation is fine).
  final hurt = earlier.any((t) => result[t.id]! < reference[t.id]!);
  if (!hurt) return pick;
  return earlier.firstWhere((t) => reference[t.id]! > 0, orElse: () => pick);
}

int _byDeadline(PlanTask a, PlanTask b) {
  final byDeadline = a.deadline.compareTo(b.deadline);
  return byDeadline != 0 ? byDeadline : a.id.compareTo(b.id);
}

/// Minutes each task can get when tasks are served in [order].
Map<String, int> _attainable(
  _Capacity capacity,
  List<PlanTask> order,
  Map<String, int> need,
  StudyPreferences prefs,
) {
  final attained = <String, int>{};
  for (final task in order) {
    var left = need[task.id] ?? 0;
    var got = 0;
    while (left > 0) {
      final chunk = left < prefs.sessionMinutes ? left : prefs.sessionMinutes;
      final minutes = capacity.take(task.deadline, chunk, prefs.breakMinutes);
      if (minutes == 0) break;
      left -= minutes;
      got += minutes;
    }
    attained[task.id] = got;
  }
  return attained;
}

/// A throw-away copy of the free time that simulations can use up.
class _Capacity {
  _Capacity(List<DayFreeTime> days)
    : _days = [
        for (final d in days)
          (
            date: d.date,
            slots: [
              for (final s in d.slots) [s.startMinute, s.endMinute],
            ],
            cap: [d.capacityMinutes],
          ),
      ];

  final List<({LocalDate date, List<List<int>> slots, List<int> cap})> _days;

  /// Uses up to [minutes] from the earliest free time ending by [deadline],
  /// plus a [breakMinutes] buffer after it. Returns the minutes taken.
  int take(DateTime deadline, int minutes, int breakMinutes) {
    for (final day in _days) {
      final dayStart = day.date.midnightLike(deadline);
      if (!deadline.isAfter(dayStart)) return 0;
      if (day.cap[0] <= 0) continue;
      final cutoff =
          deadline.isBefore(day.date.addDays(1).midnightLike(deadline))
          ? minuteOfDay(deadline)
          : 1440;
      for (final slot in day.slots) {
        final end = slot[1] < cutoff ? slot[1] : cutoff;
        var dur = end - slot[0];
        if (dur <= 0) continue;
        if (dur > minutes) dur = minutes;
        if (dur > day.cap[0]) dur = day.cap[0];
        final used = slot[0] + dur + breakMinutes;
        reserveUntil(day.slots, used);
        day.cap[0] -= dur;
        return dur;
      }
    }
    return 0;
  }
}
