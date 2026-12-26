/// Hybrid priority score (SF-018).
///
/// Follows docs/SCHEDULING_ENGINE.md → "Priority score".
/// Pure Dart: no Flutter, Firebase, I/O or `DateTime.now()`.
library;

import '../planner_input.dart';
import '../time_slot.dart';
import 'time_slot_generator.dart';

/// A task with its score parts (each 0–100) and total score.
class TaskScore {
  const TaskScore({
    required this.task,
    required this.urgency,
    required this.workloadPressure,
    required this.score,
  });

  final PlanTask task;
  final int urgency;
  final int workloadPressure;

  /// 0.45·urgency + 0.25·priority + 0.15·difficulty + 0.15·workload.
  final double score;
}

/// Overdue only when `now > deadline` (D-025).
bool isOverdue(PlanTask task, DateTime now) => now.isAfter(task.deadline);

/// Urgency from hours left until the deadline (table in the spec).
int urgencyFor(double hoursLeft) {
  if (hoursLeft < 12) return 100;
  if (hoursLeft <= 24) return 90;
  if (hoursLeft <= 48) return 75;
  if (hoursLeft <= 72) return 60;
  if (hoursLeft <= 168) return 40;
  return 15;
}

/// Scores [task]. [usableMinutes] is the study capacity left before
/// `min(deadline, horizon end)` (see [usableMinutesBefore]).
TaskScore scoreTask(
  PlanTask task, {
  required DateTime now,
  required int usableMinutes,
}) {
  final hoursLeft = task.deadline.difference(now).inMinutes / 60;
  final urgency = urgencyFor(hoursLeft);
  final int pressure;
  if (usableMinutes <= 0) {
    pressure = task.remainingMinutes > 0 ? 100 : 0;
  } else {
    final percent = task.remainingMinutes * 100 ~/ usableMinutes;
    pressure = percent > 100 ? 100 : percent;
  }
  return TaskScore(
    task: task,
    urgency: urgency,
    workloadPressure: pressure,
    score:
        0.45 * urgency +
        0.25 * task.priority.score +
        0.15 * task.difficulty.score +
        0.15 * pressure,
  );
}

/// Sort order: higher score first, then earlier deadline, then task ID.
int compareScores(TaskScore a, TaskScore b) {
  final byScore = b.score.compareTo(a.score);
  if (byScore != 0) return byScore;
  final byDeadline = a.task.deadline.compareTo(b.task.deadline);
  if (byDeadline != 0) return byDeadline;
  return a.task.id.compareTo(b.task.id);
}

/// Study minutes available before [limit]: free minutes before [limit] on
/// each day, capped by that day's capacity.
int usableMinutesBefore(List<DayFreeTime> days, DateTime limit) {
  var total = 0;
  for (final day in days) {
    final dayStart = day.date.midnightLike(limit);
    if (!limit.isAfter(dayStart)) break;
    final cutoff = limit.isBefore(day.date.addDays(1).midnightLike(limit))
        ? minuteOfDay(limit)
        : 1440;
    var free = 0;
    for (final slot in day.slots) {
      final end = slot.endMinute < cutoff ? slot.endMinute : cutoff;
      if (end > slot.startMinute) free += end - slot.startMinute;
    }
    total += free < day.capacityMinutes ? free : day.capacityMinutes;
  }
  return total;
}

/// Short human-readable reason, e.g.
/// "Due in 25 h, low priority, medium difficulty, needs 38% of your free time".
String explainScore(TaskScore s, DateTime now) {
  final hours = s.task.deadline.difference(now).inHours;
  final due = hours < 48 ? 'Due in $hours h' : 'Due in ${hours ~/ 24} days';
  const difficulty = {
    PlanLevel.low: 'easy',
    PlanLevel.medium: 'medium',
    PlanLevel.high: 'hard',
  };
  return '$due, ${s.task.priority.name} priority, '
      '${difficulty[s.task.difficulty]} course, '
      'needs ${s.workloadPressure}% of your free time';
}
