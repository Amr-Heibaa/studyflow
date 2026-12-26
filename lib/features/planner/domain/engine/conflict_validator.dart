/// Checks one study session against all planning rules (SF-017).
///
/// Used for manual moves (SF-025) and for re-checking pinned sessions
/// (SF-019). Pure Dart: no Flutter, Firebase, I/O or `DateTime.now()`.
library;

import '../../../../models/study_session.dart';
import '../planner_input.dart';
import '../time_slot.dart';
import 'time_slot_generator.dart';

/// Returns why [slot] is not allowed for [task]; empty means it is valid.
///
/// [otherSessions] are the sessions it must not clash with (the accepted
/// plan or the other pins), without the session being moved.
List<String> validateSession(
  PlanInput input, {
  required PlanTask task,
  required TimeSlot slot,
  List<StudySession> otherSessions = const [],
}) {
  final reasons = <String>[];
  final date = LocalDate.fromDateTime(slot.start);
  final minutes = slot.end.difference(slot.start).inMinutes;

  if (slot.start.isBefore(input.now)) {
    reasons.add('This time has already passed.');
  }
  if (!horizonDates(input).contains(date)) {
    reasons.add('Pick a time within the next 7 days.');
  }
  final endMinute = exclusiveEndMinute(date, slot.end);
  if (endMinute == null || endMinute <= minuteOfDay(slot.start)) {
    reasons.add('A session must end on the same day it starts.');
    return reasons; // the checks below work within one day
  }
  if (slot.end.isAfter(task.deadline)) {
    reasons.add('The session ends after the task deadline.');
  }

  final range = MinuteRange(minuteOfDay(slot.start), endMinute);
  for (final c in input.classes) {
    if (c.dayOfWeek == date.isoWeekday && c.time.overlaps(range)) {
      reasons.add('It overlaps one of your classes.');
      break;
    }
  }
  final fitsOpenTime = openTimeOn(input, date).any(
    (open) =>
        open.startMinute <= range.startMinute &&
        range.endMinute <= open.endMinute,
  );
  if (!fitsOpenTime) {
    reasons.add('It is outside your available study time.');
  }

  final sameDay = otherSessions
      .where((s) => LocalDate.fromDateTime(s.startAt) == date)
      .toList();
  final breakGap = Duration(minutes: input.prefs.breakMinutes);
  final ongoingIds = input.ongoing.map((s) => s.id).toSet();
  for (final other in otherSessions.where(
    (s) =>
        LocalDate.fromDateTime(s.startAt) == date || ongoingIds.contains(s.id),
  )) {
    final otherSlot = TimeSlot(other.startAt, other.endAt);
    if (otherSlot.overlaps(slot)) {
      reasons.add('It overlaps another study session.');
      break;
    }
    final withBreak = TimeSlot(
      other.startAt.subtract(breakGap),
      other.endAt.add(breakGap),
    );
    if (withBreak.overlaps(slot)) {
      reasons.add(
        'Leave a ${input.prefs.breakMinutes}-minute break '
        'between study sessions.',
      );
      break;
    }
  }

  final loggedToday = date == LocalDate.fromDateTime(input.now)
      ? input.logsToday.fold(0, (sum, log) => sum + log.actualMinutes)
      : 0;
  final plannedThatDay = sameDay.fold(0, (sum, s) => sum + s.plannedMinutes);
  if (loggedToday + plannedThatDay + minutes > input.prefs.dailyLimitMinutes) {
    reasons.add('It goes over your daily study limit.');
  }

  final plannedForTask = otherSessions
      .where((s) => s.taskId == task.id)
      .fold(0, (sum, s) => sum + s.plannedMinutes);
  if (plannedForTask + minutes > task.remainingMinutes) {
    reasons.add('It plans more minutes than the task has left.');
  }

  return reasons;
}
