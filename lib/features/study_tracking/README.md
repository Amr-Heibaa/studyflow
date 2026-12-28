# feature: study_tracking

Focus timer, manual log, idempotent workload transaction (FR-09; S18, S21-S22).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## SFP-31 transaction handoff (D-036/D-039/D-040)

Persist actual studied minutes only as idempotent `StudyLog.actualMinutes`.
Duplicate submissions must not add another log or inflate analytics. If the
existing study-log contract permits logging against a completed task, the
atomic transaction must preserve `status == completed`, the original
`completedAt`, existing logs and `remainingMinutes == 0`; it must never reopen
the task or restore schedulable workload. Workload fields are not an actual-time
source, and `estimatedMinutes - remainingMinutes` must never be reported as
studied time.

## SFP-59 — study-log security rules (D-053)

- `firestore.rules` makes `studyLogs` create-only and accepts a new log only
  in the recording commit: task decrement, session completion, exactly one
  `inputRevision` step and `plannerState.lastStudyLogId == logId`.
  Tests: `test/security/study_log_rules.test.js`.
- Limits: manual 1–600 min, timer 1–1440 min (`StudyLog.maxMinutesFor`),
  checked by the repositories (`minutesOutOfRange`) and the rules. S21
  refuses a timer above 1440 min and offers a manual log; nothing is cut.
- Times: `createdAt` within 5 min of the server; timer `studiedAt ==
  createdAt`; manual back-dating at most 6 × 24 h.
- A new session log needs a session stored as `planned` (missed included);
  completed or cancelled ones fail with `sessionNotPlanned`. An existing log
  still returns `alreadyRecorded`, also when a concurrent save won the race
  and the rules deny the second commit.
- The rules judge a commit against the data as it is when it arrives, so a
  commit built on stale reads (a concurrent log on the same task) is denied
  instead of retried by Firestore. The repository retries it with fresh reads,
  at most 3 attempts; a real denial stays denied.
- Logs read from Firestore are never rejected for the limits.

## SF-028 (SFP-32) — planned sessions

| Piece | Behaviour |
|---|---|
| S18 → S21 | "Start focus timer" passes `sessionId`; the log ID is `StudyLog.idForSession(sessionId)` |
| S18 → S22 | "Log time manually" (also for a missed session): course and task fixed to the session, minutes prefilled with the planned length, same session log ID |
| Once per session | Timer and manual log share the session log ID, so whichever saves second gets `alreadyRecorded` and says nothing was added twice |
| After a log | The transaction marks the session `completed` and bumps `inputRevision`; S18 closes ("Study time logged for this session."). The Planner shows "out of date" (`PlannerView.isOutOfDate`, D-043) and `studyLogsProvider` emits the new log for statistics (SF-032) |
| Exhausted estimate | When a log uses up the remaining minutes, `offerToCompleteTask` asks "Mark complete" / "Keep open". Only "Mark complete" completes the task, through `TaskController.complete` (D-040) |
| Lifecycle | Elapsed time is read from the clock; resuming the app repaints at once (`didChangeAppLifecycleState`) |

## SF-027 (SFP-31) — Record study transaction

`data/firebase_study_log_repository.dart` is behind `studyLogRepositoryProvider`.
One transaction per `recordStudySession`, reads first:

| Case | Result |
|---|---|
| log ID already stored | `alreadyRecorded`, **no writes** (one log, one decrement) |
| task missing / deleted | `StudyLogRepositoryFailure(taskNotFound / deletedTask)`, no writes |
| log course ≠ task course, or session of another task | `mismatchedLog`, no writes |
| `sessionId` set but session missing | `sessionNotFound`, no writes |
| no `plannerState/current` | `accountSetupIncomplete`, no writes |
| otherwise | write log; `remainingMinutes = max(0, remaining − actual)`; linked `planned` session → `completed`; `inputRevision + 1`; task `status`/`completedAt` untouched |

Streams follow D-044: `studyLogsOf(repository)` (family, retry by invalidating
it) and the `studyLogsProvider` facade built with `watchAccountData`; it is in
`test/account_isolation/`. Controllers read the repository before their first
`await` and drop late results. S22 warns before a log uses up the remaining
estimate; `FocusTimerScreen(remainingMinutes:)` does the same in its finish
dialog. Failures show `studyLogErrorMessage`. Emulator tests:
`integration_test/study_log_repository_emulator_test.dart`.

## SF-022 (SFP-26) — what exists now

| Piece | File | Notes |
|---|---|---|
| Pure timer | `domain/focus_timer.dart` | Elapsed time is read from the injected clock, never counted from ticks, so backgrounding or rebuilds lose nothing; a backwards clock never gives negative time |
| Manual form rules | `domain/manual_log_input.dart` | Course and task required; whole minutes 1–600; dated today … 6 days ago (`studiedAt = now − days`, never in the future) |
| Providers | `providers/study_tracking_providers.dart` | `studyTrackingClockProvider`, `studyLogIdGeneratorProvider`, `studyLogRepositoryProvider`, `studyLogControllerProvider` (S22), `focusTimerControllerProvider(FocusTimerTarget)` (S21) |
| In-memory repository | `data/in_memory_study_log_repository.dart` | Was the SF-022 mock; since SF-027 only tests use it |
| S21 Focus Timer | `presentation/screens/focus_timer_screen.dart` | `FocusTimerScreen(taskId, courseId, taskTitle, courseName?, targetMinutes)`; Start / Pause / Resume / Finish; Finish asks to confirm; leaving with unsaved time asks to discard |
| S22 Manual Study Log | `presentation/screens/manual_study_log_screen.dart` | `ManualStudyLogScreen(initialCourseId?, initialTaskId?, initialMinutes?)`; pops `true` after a save |

One log per action: a timer run and an opened manual form each get **one** log
ID that every retry reuses, and a second request while one is saving sends
nothing (`busy`). Cancel, discard and "Keep going" never record.

S18 opens both screens for its session (SF-028). S11 opens S22 for its task
("Log study time", SF-034). A session can still be logged after its task moved
to another course; the log then belongs to the task's course. Manual logs always need a task, because `StudyLog.taskId` is
required (the prototype's "General study" choice is not offered).

## Jira tasks touching this folder (key — owner — title)

- SFP-10 (SF-006) — M5 George Bassem — Verify Android OCR and define study log contract
- SFP-26 (SF-022) — M5 George Bassem — Implement timer controller and manual study log input seam
- SFP-31 (SF-027) — M5 George Bassem — Implement idempotent study log and remaining workload transaction
- SFP-32 (SF-028) — M5 George Bassem — Integrate focus timer and manual logging with planned sessions
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
