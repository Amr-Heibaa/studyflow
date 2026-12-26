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

## SF-022 (SFP-26) — what exists now

| Piece | File | Notes |
|---|---|---|
| Pure timer | `domain/focus_timer.dart` | Elapsed time is read from the injected clock, never counted from ticks, so backgrounding or rebuilds lose nothing; a backwards clock never gives negative time |
| Manual form rules | `domain/manual_log_input.dart` | Course and task required; whole minutes 1–600; dated today … 6 days ago (`studiedAt = now − days`, never in the future) |
| Providers | `providers/study_tracking_providers.dart` | `studyTrackingClockProvider`, `studyLogIdGeneratorProvider`, `studyLogRepositoryProvider`, `studyLogControllerProvider` (S22), `focusTimerControllerProvider(FocusTimerTarget)` (S21) |
| Temporary repository | `data/in_memory_study_log_repository.dart` | "Mock log repository initially": logs live in memory and change no task. **SF-027 replaces the body of `studyLogRepositoryProvider`**; log streams it adds must follow the account rule in `docs/ARCHITECTURE.md` (SFP-48); screens and controllers stay the same |
| S21 Focus Timer | `presentation/screens/focus_timer_screen.dart` | `FocusTimerScreen(taskId, courseId, taskTitle, courseName?, targetMinutes)`; Start / Pause / Resume / Finish; Finish asks to confirm; leaving with unsaved time asks to discard |
| S22 Manual Study Log | `presentation/screens/manual_study_log_screen.dart` | `ManualStudyLogScreen(initialCourseId?, initialTaskId?, initialMinutes?)`; pops `true` after a save |

One log per action: a timer run and an opened manual form each get **one** log
ID that every retry reuses, and a second request while one is saving sends
nothing (`busy`). Cancel, discard and "Keep going" never record.

Not in SF-022: entry points from S18 / S11 (SF-028, SF-034), workload update
and planner revision (SF-027), planned-session IDs (`StudyLog.idForSession`,
SF-028). Manual logs always need a task, because `StudyLog.taskId` is
required (the prototype's "General study" choice is not offered).

## Jira tasks touching this folder (key — owner — title)

- SFP-10 (SF-006) — M5 George Bassem — Verify Android OCR and define study log contract
- SFP-26 (SF-022) — M5 George Bassem — Implement timer controller and manual study log input seam
- SFP-31 (SF-027) — M5 George Bassem — Implement idempotent study log and remaining workload transaction
- SFP-32 (SF-028) — M5 George Bassem — Integrate focus timer and manual logging with planned sessions
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
