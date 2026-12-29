/// Calculates the priority score of each task.
library;

import '../planner_input.dart';
import '../time_slot.dart';
import 'time_slot_generator.dart';

/// A task with its score.
class TaskScore {
  const TaskScore({
    required this.task,
    required this.urgency,
    required this.workloadPressure,
    required this.score,
  });

  final PlanTask task;

  /// How close the deadline is, 0 to 100.
  final int urgency;

  /// How much of the free time it needs, 0 to 100.
  final int workloadPressure;

  /// The final score. The highest is planned first.
  final double score;
}

/// True if the deadline passed.
bool isOverdue(PlanTask task, DateTime now) => now.isAfter(task.deadline);

/// Less time left means a higher score.
int urgencyFor(double hoursLeft) {
  if (hoursLeft < 12) return 100;
  if (hoursLeft <= 24) return 90;
  if (hoursLeft <= 48) return 75;
  if (hoursLeft <= 72) return 60;
  if (hoursLeft <= 168) return 40;
  return 15;
}

/// Calculates the score of [task].
TaskScore scoreTask(
  PlanTask task, {
  required DateTime now,
  required int usableMinutes,
}) {
  // Hours until the deadline.
  final hoursLeft = task.deadline.difference(now).inMinutes / 60;
  final urgency = urgencyFor(hoursLeft);
  // Needed minutes compared with the free minutes.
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
        // 45% urgency, 25% priority, 15% difficulty, 15% workload.
        0.45 * urgency +
        0.25 * task.priority.score +
        0.15 * task.difficulty.score +
        0.15 * pressure,
  );
}

/// Highest score first, then the earlier deadline.
int compareScores(TaskScore a, TaskScore b) {
  final byScore = b.score.compareTo(a.score);
  if (byScore != 0) return byScore;
  final byDeadline = a.task.deadline.compareTo(b.task.deadline);
  if (byDeadline != 0) return byDeadline;
  return a.task.id.compareTo(b.task.id);
}

/// Free study minutes before [limit].
int usableMinutesBefore(List<DayFreeTime> days, DateTime limit) {
  var total = 0;
  for (final day in days) {
    final dayStart = day.date.midnightLike(limit);
    if (!limit.isAfter(dayStart)) break;
    // On the last day, stop at the limit.
    final cutoff = limit.isBefore(day.date.addDays(1).midnightLike(limit))
        ? minuteOfDay(limit)
        : 1440;
    // Add the free minutes of this day.
    var free = 0;
    for (final slot in day.slots) {
      final end = slot.endMinute < cutoff ? slot.endMinute : cutoff;
      if (end > slot.startMinute) free += end - slot.startMinute;
    }
    // Not more than the day allows.
    total += free < day.capacityMinutes ? free : day.capacityMinutes;
  }
  return total;
}

/// The reason shown to the student.
String explainScore(TaskScore s, DateTime now) {
  final hours = s.task.deadline.difference(now).inHours;
  final due = hours < 48 ? 'Due in $hours h' : 'Due in ${hours ~/ 24} days';
  // The word shown for each level.
  const difficulty = {
    PlanLevel.low: 'easy',
    PlanLevel.medium: 'medium',
    PlanLevel.high: 'hard',
  };
  return '$due, ${s.task.priority.name} priority, '
      '${difficulty[s.task.difficulty]} course, '
      'needs ${s.workloadPressure}% of your free time';
}
