/// Finds the free study time for the 7 days.
library;

import '../planner_input.dart';
import '../time_slot.dart';

/// Time for the student to review the plan.
const int reviewMinutes = 5;

/// Free study time on one day.
class DayFreeTime {
  const DayFreeTime({
    required this.date,
    required this.slots,
    required this.capacityMinutes,
  });

  final LocalDate date;

  /// The free times of the day.
  final List<MinuteRange> slots;

  /// Minutes that can still be planned this day.
  final int capacityMinutes;
}

/// The 7 days of the plan.
List<LocalDate> horizonDates(PlanInput input) {
  final today = LocalDate.fromDateTime(input.now);
  return [for (var i = 0; i < PlanInput.horizonDays; i++) today.addDays(i)];
}

/// Free time for every day.
List<DayFreeTime> generateFreeTime(PlanInput input) => [
  for (final date in horizonDates(input)) _freeTimeOn(input, date),
];

/// Available time on [date] without busy periods and classes.
List<MinuteRange> openTimeOn(PlanInput input, LocalDate date) {
  // Use the change for this date, or the weekly time.
  final override = input.overrides[date];
  final base =
      override?.availableSlots ?? input.weekly.days[date.isoWeekday] ?? [];
  // Busy times and classes.
  final blocked = [
    ...?override?.blockedSlots,
    for (final c in input.classes)
      if (c.dayOfWeek == date.isoWeekday) c.time,
  ];
  return subtractRanges(base, blocked);
}

/// Free time of one day.
DayFreeTime _freeTimeOn(PlanInput input, LocalDate date) {
  final breakMinutes = input.prefs.breakMinutes;
  final blocked = <MinuteRange>[];

  // Remove the time that already passed.
  final earliest = input.now.add(const Duration(minutes: reviewMinutes));
  final earliestDate = LocalDate.fromDateTime(earliest);
  if (date == earliestDate) {
    final minute = minuteOfDayRoundedUp(earliest);
    if (minute > 0) blocked.add(MinuteRange(0, minute));
  } else if (date.daysUntil(earliestDate) > 0) {
    blocked.add(MinuteRange(0, 1440));
  }

  // Remove pinned sessions and their breaks.
  var pinnedMinutes = 0;
  for (final session in input.pinned) {
    if (LocalDate.fromDateTime(session.startAt) != date) continue;
    pinnedMinutes += session.plannedMinutes;
    final start = minuteOfDay(session.startAt) - breakMinutes;
    final end =
        (exclusiveEndMinute(date, session.endAt) ?? 1440) + breakMinutes;
    blocked.add(MinuteRange(start < 0 ? 0 : start, end > 1440 ? 1440 : end));
  }

  // Ongoing sessions are already accepted, even if a class/availability or
  // task changed since acceptance. Reserve their interval plus a break; do
  // not emit them as pins. Clip at calendar boundaries so a session running
  // across a local midnight cannot leave its next-day portion unblocked.
  final dayStart = date.midnightLike(input.now);
  final dayEnd = date.addDays(1).midnightLike(input.now);
  for (final session in input.ongoing) {
    if (LocalDate.fromDateTime(session.startAt) == date) {
      pinnedMinutes += session.plannedMinutes;
    }
    final bufferedStart = session.startAt.subtract(
      Duration(minutes: breakMinutes),
    );
    final bufferedEnd = session.endAt.add(Duration(minutes: breakMinutes));
    if (!bufferedStart.isBefore(dayEnd) || !dayStart.isBefore(bufferedEnd)) {
      continue;
    }
    final start = bufferedStart.isBefore(dayStart)
        ? 0
        : minuteOfDay(bufferedStart);
    final end = !bufferedEnd.isBefore(dayEnd)
        ? 1440
        : minuteOfDayRoundedUp(bufferedEnd);
    if (start < end) blocked.add(MinuteRange(start, end));
  }

  // Free time without the blocked times.
  final slots = subtractRanges(openTimeOn(input, date), blocked);

  final freeMinutes = slots.fold(0, (sum, r) => sum + r.durationMinutes);
  // Minutes already studied today.
  final loggedMinutes = date == LocalDate.fromDateTime(input.now)
      ? input.logsToday.fold(0, (sum, log) => sum + log.actualMinutes)
      : 0;
  // What is left of the daily limit.
  final budget = input.prefs.dailyLimitMinutes - loggedMinutes - pinnedMinutes;
  final capacity = freeMinutes < budget ? freeMinutes : budget;

  return DayFreeTime(
    date: date,
    slots: slots,
    capacityMinutes: capacity < 0 ? 0 : capacity,
  );
}

/// Removes the [blocked] times from [base].
List<MinuteRange> subtractRanges(
  List<MinuteRange> base,
  List<MinuteRange> blocked,
) {
  var free = MinuteRange.normalize(base);
  for (final block in MinuteRange.normalize(blocked)) {
    free = [
      for (final range in free) ...[
        // Keep the part before the block.
        if (range.startMinute < block.startMinute)
          MinuteRange(
            range.startMinute,
            range.endMinute < block.startMinute
                ? range.endMinute
                : block.startMinute,
          ),
        // Keep the part after the block.
        if (range.endMinute > block.endMinute)
          MinuteRange(
            range.startMinute > block.endMinute
                ? range.startMinute
                : block.endMinute,
            range.endMinute,
          ),
      ],
    ];
  }
  return free;
}

/// Consume the allocated session and its minimum break across every remaining
/// free interval of the same calendar day. Existing gaps count toward the
/// break; never move a later interval backwards or reserve the next day.
void reserveUntil(List<List<int>> slots, int usedUntil) {
  for (final slot in slots) {
    if (slot[0] < usedUntil) {
      slot[0] = usedUntil < slot[1] ? usedUntil : slot[1];
    }
  }
}

/// Minutes from midnight.
int minuteOfDay(DateTime time) => time.hour * 60 + time.minute;

/// Midnight of the next calendar day is the exclusive 1440 boundary; any
/// other cross-date end is invalid for a single-day interval.
int? exclusiveEndMinute(LocalDate date, DateTime end) {
  if (LocalDate.fromDateTime(end) == date) return minuteOfDay(end);
  if (LocalDate.fromDateTime(end) == date.addDays(1) &&
      end.hour == 0 &&
      end.minute == 0 &&
      end.second == 0 &&
      end.millisecond == 0 &&
      end.microsecond == 0) {
    return 1440;
  }
  return null;
}

/// Minutes from midnight, rounded up.
int minuteOfDayRoundedUp(DateTime time) =>
    minuteOfDay(time) +
    (time.second > 0 || time.millisecond > 0 || time.microsecond > 0 ? 1 : 0);
