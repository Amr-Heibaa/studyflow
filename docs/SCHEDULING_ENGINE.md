# StudyFlow — Adaptive Study Planner engine

Owner role: **M4**. Tasks: SF-005 (interfaces/fixtures), SF-017 (free time + conflicts), SF-018 (scoring + deadline protection), SF-019 (generator), SF-024–SF-026 (repository, UI, replanning), SF-036 (regression QA). Location: `lib/features/planner/domain/engine/` — **pure Dart**: no `package:flutter`, no Firebase, no I/O, no `DateTime.now()`.

## Contract
```dart
PlanResult generatePlan(PlanInput input);

class PlanInput {
  final DateTime now;              // injected, timezone-aware local time
  final String timeZone;           // IANA
  final List<TaskInput> tasks;     // active only (not completed/deleted/archived)
  final List<ClassSlot> classes;   // recurring timetable
  final WeeklyAvailability weekly;
  final Map<LocalDate, DateOverride> overrides;
  final List<PlannedSession> pinned;   // isPinned sessions to keep/validate
  final List<PlannedSession> ongoing;  // optional; already-started sessions to reserve, not emit (D-043)
  final List<StudyLogEntry> logsToday; // for daily limit
  final StudyPreferences prefs;    // sessionMinutes, breakMinutes, dailyLimitMinutes
}

class PlanResult {
  final List<ProposedSession> sessions;
  final List<PlanWarning> warnings;          // shortage, overdue, zero-remaining, invalid pin…
  final Map<String, String> explanations;    // taskId → human-readable reason
}
```
Exact type names are fixed by SF-005 and documented in `ARCHITECTURE.md`; the semantics below are binding.

## Horizon
Seven local calendar days **including today**: `[startOfDay(now), startOfDay(now)+7 days)`, never earlier than `now`. Not Monday–Sunday.

## Free-time computation (SF-017)
For each local date in the horizon:
1. Base = `override.availableSlots` if an override exists for that date, otherwise `weekly.days[dayOfWeek]`.
2. Subtract `override.blockedSlots`, every class instance for that weekday, and everything before `now` + 5 minutes, the time to review and accept the plan (`reviewMinutes`, D-048). In a week when the clocks change, `PlannerSnapshot` also passes the skipped or repeated hour, and the minute before it, as busy time, because a session there cannot be saved (D-042, D-P21).
3. Subtract valid pinned and ongoing sessions **plus** required break buffers around them (D-043). An ongoing session remains immutable, may reserve time across the profile-local midnight, and is counted against its task's remaining workload and its start-day planned budget without decrementing persisted work.
4. Normalise (sort, merge overlaps), drop fragments shorter than 1 minute.
5. Day capacity = `min(sum(free minutes), dailyLimitMinutes − loggedToday − alreadyPlannedThatDay)`. **Availability minutes ≠ study capacity** — breaks and the daily limit reduce capacity.

## Priority score (SF-018)
`S = 0.45·urgency + 0.25·studentPriority + 0.15·difficulty + 0.15·workloadPressure` (each 0–100). Weights are proposed defaults; change only via `DECISIONS.md`.

| Hours until deadline `h` | urgency |
|---|---|
| `h < 12` | 100 |
| `12 ≤ h ≤ 24` | 90 |
| `24 < h ≤ 48` | 75 |
| `48 < h ≤ 72` | 60 |
| `72 < h ≤ 168` | 40 |
| `h > 168` | 15 |

Student priority / course difficulty: low/easy = 20, medium = 60, high/hard = 100.
`workloadPressure = min(100, remainingMinutes / usableMinutesBefore(min(deadline, horizonEnd)) × 100)`; if usable minutes = 0 and remaining > 0 ⇒ 100 + warning.
Score is recalculated before each allocation. Ties: earliest deadline, then stable task ID.

## Deadline protection (SF-018)
1. Build a **reference** greedy earliest-deadline-first (EDF) allocation over remaining capacity (respecting pins, daily budgets, breaks and per-task deadline cut-offs).
2. For a candidate allocation of the highest-score task, simulate the remaining capacity and recompute the attainable minutes for every task with an **earlier deadline**.
3. If the candidate lowers any earlier-deadline task's attainable minutes below the reference, allocate the earliest-deadline task instead (partial allocation allowed when full completion is impossible).
4. Recompute after every allocation. The engine does **not** claim a globally optimal schedule.

## Allocation loop (SF-019)
```
eligible = tasks where status != completed && !deleted && !archivedCourse
for t in eligible:
  if isOverdue(t, now)          -> warning OVERDUE   // boundary per D-P03 (not scheduled; student may change deadline)
  if t.remaining == 0          -> warning ZERO_REMAINING (ask to complete or re-estimate)
validate pinned sessions -> keep valid, emit INVALID_PIN with proposed fix (relocate/shorten/remove)
need[t] = t.remaining - pinnedMinutes(t)            // never schedule more than remaining
loop:
  candidates = tasks with need > 0 and some free slot before min(deadline, horizonEnd)
  if none: break
  pick = protectDeadlines(argmax score(candidates))
  slot = earliest free slot usable by pick (before its deadline)
  dur  = min(prefs.sessionMinutes, need[pick], slot.length, dayCapacityLeft, minutesUntilDeadline)
  if dur <= 0: mark slot/task unusable; continue      // guarantees progress, no infinite loop
  emit session; need[pick] -= dur; reserve through session end + breakMinutes across all same-day free slots (existing gaps count; D-045)
after loop:
  for t with need > 0:
    deadline within horizon -> SHORTAGE warning (partial allocation shown)
    deadline after horizon  -> BACKLOG note (not a missed deadline)
```
Short final sessions are allowed (e.g. 65 min ⇒ 50 + 15). No session ends after its task deadline. The configured minimum break applies between consecutive same-profile-local-day sessions, even across separate availability slots; gaps count toward it. No padding past the day boundary or forced extra study minutes; insufficient capacity follows the existing shortage/backlog behavior (D-045). The deadline-protection simulation uses the identical reservation rule.

## Proposals, acceptance and manual moves
- Engine output is a **proposal** with reasons, diffs vs the accepted plan and warnings. Accepted plan is never replaced automatically.
- Replan triggers (SF-026): task create/edit/delete/complete, duration/priority/difficulty change, class or availability change, preference change, missed session, timer/manual log.
- Adaptive replanning (SF-026): the triggers above raise `inputRevision`; a missed session is recognised from its end time (nothing is written). Each situation (revisions + missed sessions) is proposed once, so a rejected or failed proposal does not loop. One that failed, for example because the connection drops in the background, is tried again when the app is resumed. No automatic proposal replaces one that is being reviewed. The first plan is only made when the student asks.
- Reject ⇒ keep current plan, flag sessions that became invalid (`PlannerSnapshot.invalidSessions`, checked in time order so only the surplus is flagged).
- Manual move (SF-025) validated against availability, classes, blocks, past time, deadline, overlaps, breaks, daily budget and remaining workload; invalid moves are refused with a reason. A successful manual move pins the session atomically (D-041 amendment, SFP-49); valid moved pins are retained by existing pin validation in subsequent planning. Manual unpinning (SFP-50 / D-041) clears a future planned pin atomically without moving it; the `inputRevision` change makes adaptive replanning offer a new proposal, and only an accepted plan may reschedule it. A later successful move pins it again. No change to engine constraints.
- Acceptance transaction and stale check: see `DATABASE_DESIGN.md` → Revisions and transactions.

## Required regression tests (`test/planner/`)
| ID | Scenario | Expected |
|---|---|---|
| TC-01 | Normal week with enough free time | Valid 7-day plan; all constraints respected |
| TC-02 | No availability at all | No sessions; shortage warnings |
| TC-03 | Partial shortage | Partial allocation + actionable warning |
| TC-04 | Class overlaps availability | No session overlaps class instances |
| TC-05 | Task needs 65 min, session pref 50 | Sessions 50 + 15 |
| TC-06 | Daily limit with existing logs | Logged + planned ≤ dailyLimit |
| TC-07 | Missed session | Recovery proposal; accepted plan unchanged until accept |
| TC-08 | 90-min quiz tomorrow 10:00, no time tomorrow, later project higher score | Quiz allocated today ahead of project |
| TC-09 | Invalid manual move | Refused with reason |
| TC-10 | Completed task | Not scheduled |
| TC-11 | Invalid/oversized pins; multiple pins exceeding work | Flagged; total never exceeds remaining |
| TC-12 | Reject proposal | Current plan kept |
| TC-13 | Timer finish recorded twice | One log; remaining decremented once |
| TC-14 | Overdue boundary at exact timestamp | Behaviour one minute before, at, and one minute after the deadline matches the rule chosen in SF-003 (**`deadline == now` inclusive/exclusive is not yet decided** — see `DECISIONS.md` D-P03) |
| TC-15 | Estimate exhausted (remaining 0) but incomplete | Prompt; not scheduled |
| TC-16 | Stale proposal | Acceptance rejected |
| TC-17 | Deadline beyond 7 days | Backlog note, not false overdue/missed |
| TC-18 | Breaks incl. adjacency to pinned sessions and split availability (D-045) | Break buffers respected; generated plan passes repository validation |

`scheduling_regression_test.dart` (SF-036) also checks every rule on seeded random weeks, including clock-change weeks, and accepts each plan through the repository validation. Results: `TEST_RESULTS.md`.

Extra edge cases: deadline inside a short slot, overlapping availability normalisation, day rollover at midnight, DST transitions, duplicate log, cross-account isolation (repository level).
