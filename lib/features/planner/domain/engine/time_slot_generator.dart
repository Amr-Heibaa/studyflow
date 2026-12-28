/// Free-time computation for the 7-day plan (SF-017).
///
/// Follows docs/SCHEDULING_ENGINE.md → "Free-time computation".
/// Pure Dart: no Flutter, Firebase, I/O or `DateTime.now()`.
library;

import '../planner_input.dart';
import '../time_slot.dart';

/// New sessions start at least this long after `input.now`, so the student
/// can review and accept a plan before its first session starts.
const int reviewMinutes = 5;

/// Free study time on one local date of the horizon.
class DayFreeTime {
  const DayFreeTime({
    required this.date,
    required this.slots,
    required this.capacityMinutes,
  });

  final LocalDate date;

  /// Free intervals, sorted and non-overlapping.
  final List<MinuteRange> slots;

  /// Minutes that may still be planned this day: free minutes, capped by
  /// the daily limit minus logged and pinned minutes. Never below 0.
  final int capacityMinutes;
}

/// The 7 local dates of the plan, starting with the date of `input.now`.
List<LocalDate> horizonDates(PlanInput input) {
  final today = LocalDate.fromDateTime(input.now);
  return [for (var i = 0; i < PlanInput.horizonDays; i++) today.addDays(i)];
}

/// Free time for every date of the horizon.
List<DayFreeTime> generateFreeTime(PlanInput input) => [
  for (final date in horizonDates(input)) _freeTimeOn(input, date),
];

/// Availability on [date] after overrides, busy periods and classes
/// (steps 1–2 without past time). Also used by the conflict validator.
List<MinuteRange> openTimeOn(PlanInput input, LocalDate date) {
  final override = input.overrides[date];
  final base =
      override?.availableSlots ?? input.weekly.days[date.isoWeekday] ?? [];
  final blocked = [
    ...?override?.blockedSlots,
    for (final c in input.classes)
      if (c.dayOfWeek == date.isoWeekday) c.time,
  ];
  return subtractRanges(base, blocked);
}

DayFreeTime _freeTimeOn(PlanInput input, LocalDate date) {
  final breakMinutes = input.prefs.breakMinutes;
  final blocked = <MinuteRange>[];

  // Step 2: time already gone, plus the review time (it may pass midnight).
  final earliest = input.now.add(const Duration(minutes: reviewMinutes));
  final earliestDate = LocalDate.fromDateTime(earliest);
  if (date == earliestDate) {
    final minute = minuteOfDayRoundedUp(earliest);
    if (minute > 0) blocked.add(MinuteRange(0, minute));
  } else if (date.daysUntil(earliestDate) > 0) {
    blocked.add(MinuteRange(0, 1440));
  }

  // Step 3: pinned sessions plus a break before and after each one.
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

  // Step 4: subtract and normalise.
  final slots = subtractRanges(openTimeOn(input, date), blocked);

  // Step 5: capacity.
  final freeMinutes = slots.fold(0, (sum, r) => sum + r.durationMinutes);
  final loggedMinutes = date == LocalDate.fromDateTime(input.now)
      ? input.logsToday.fold(0, (sum, log) => sum + log.actualMinutes)
      : 0;
  final budget = input.prefs.dailyLimitMinutes - loggedMinutes - pinnedMinutes;
  final capacity = freeMinutes < budget ? freeMinutes : budget;

  return DayFreeTime(
    date: date,
    slots: slots,
    capacityMinutes: capacity < 0 ? 0 : capacity,
  );
}

/// [base] minus every range in [blocked]; result sorted, merged, no gaps
/// shorter than one minute.
List<MinuteRange> subtractRanges(
  List<MinuteRange> base,
  List<MinuteRange> blocked,
) {
  var free = MinuteRange.normalize(base);
  for (final block in MinuteRange.normalize(blocked)) {
    free = [
      for (final range in free) ...[
        if (range.startMinute < block.startMinute)
          MinuteRange(
            range.startMinute,
            range.endMinute < block.startMinute
                ? range.endMinute
                : block.startMinute,
          ),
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

/// Minutes from local midnight of [time] (seconds ignored).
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

/// Like [minuteOfDay] but a partly-gone minute counts as gone.
int minuteOfDayRoundedUp(DateTime time) =>
    minuteOfDay(time) +
    (time.second > 0 || time.millisecond > 0 || time.microsecond > 0 ? 1 : 0);
