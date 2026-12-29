/// Protects tasks with close deadlines.
library;

import '../planner_input.dart';
import '../time_slot.dart';
import 'time_slot_generator.dart';

/// Chooses the task that gets the next session.
PlanTask protectDeadlines({
  required PlanTask pick,
  required List<PlanTask> candidates,
  required Map<String, int> need,
  required List<DayFreeTime> freeTime,
  required StudyPreferences prefs,
}) {
  // Tasks with a deadline before [pick].
  final edfOrder = [...candidates]..sort(_byDeadline);
  final earlier = edfOrder
      .where((t) => t.deadline.isBefore(pick.deadline))
      .toList();
  if (earlier.isEmpty) return pick;

  // 1. Minutes each task can get now.
  final reference = _attainable(_Capacity(freeTime), edfOrder, need, prefs);

  // 2. Try giving [pick] a session first.
  final simulated = _Capacity(freeTime);
  final pickNeed = need[pick.id] ?? 0;
  final taken = simulated.take(
    pick.deadline,
    pickNeed < prefs.sessionMinutes ? pickNeed : prefs.sessionMinutes,
    prefs.breakMinutes,
  );
  final afterPick = {...need, pick.id: pickNeed - taken};
  final result = _attainable(simulated, edfOrder, afterPick, prefs);

  // 3. If an earlier deadline loses time, choose it instead.
  final hurt = earlier.any((t) => result[t.id]! < reference[t.id]!);
  if (!hurt) return pick;
  return earlier.firstWhere((t) => reference[t.id]! > 0, orElse: () => pick);
}

/// Earlier deadline first.
int _byDeadline(PlanTask a, PlanTask b) {
  final byDeadline = a.deadline.compareTo(b.deadline);
  return byDeadline != 0 ? byDeadline : a.id.compareTo(b.id);
}

/// Minutes each task can get in this order.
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
    // Take sessions until the work or the free time ends.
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

/// A copy of the free time for the simulation.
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

  /// The free times and the minutes left on each day.
  final List<({LocalDate date, List<List<int>> slots, List<int> cap})> _days;

  /// Uses free time before [deadline] and returns the minutes taken.
  int take(DateTime deadline, int minutes, int breakMinutes) {
    for (final day in _days) {
      final dayStart = day.date.midnightLike(deadline);
      // This day is after the deadline.
      if (!deadline.isAfter(dayStart)) return 0;
      // This day is full.
      if (day.cap[0] <= 0) continue;
      // On the deadline day, stop at the deadline.
      final cutoff =
          deadline.isBefore(day.date.addDays(1).midnightLike(deadline))
          ? minuteOfDay(deadline)
          : 1440;
      for (final slot in day.slots) {
        final end = slot[1] < cutoff ? slot[1] : cutoff;
        var dur = end - slot[0];
        if (dur <= 0) continue;
        // Not more than needed or than the day allows.
        if (dur > minutes) dur = minutes;
        if (dur > day.cap[0]) dur = day.cap[0];
        // This time and its break are now used.
        final used = slot[0] + dur + breakMinutes;
        reserveUntil(day.slots, used);
        day.cap[0] -= dur;
        return dur;
      }
    }
    return 0;
  }
}
