# feature: tasks

Academic task CRUD with soft delete, search/filter, derived overdue (FR-04; S10-S12).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore or SQLite.

## Implemented data layer (SFP-16)

- `data/firebase_task_repository.dart`: owner-scoped reactive task stream and
  transactional create, edit, soft-delete and complete operations. Cancelling
  `watchTasks` cancels its Firestore listener at once; its first error ends the
  stream (SFP-46).
- `data/task_repository_failure.dart`: typed failures with safe user-facing
  messages.
- Every task mutation increments `plannerState/current.inputRevision` in the
  same transaction. Edits preserve the latest stored study progress using
  D-036 and never trust a form's `remainingMinutes` or completed state.
- Editing requires an active target course. A task whose course was archived
  can only be edited by moving it to an active course; delete and complete
  remain available.
- `taskRepositoryProvider` is owned by SFP-17; SFP-16 does not add a provider.
- `tasksProvider` shows the current account's `tasksOf` stream; invalidate
  `tasksOf` to retry (SFP-48).

## Implemented presentation layer (SFP-17)

- S10–S12 task list, details and add/edit form with reactive repository state,
  combined title/course/type/status/priority filters and confirmed lifecycle
  actions.
- Deadline input/display uses the student's profile IANA zone through the
  shared `core/utils/time_zone_converter.dart`; UTC remains the stored model
  contract (D-037).
- Scanner entry uses the optional D-038 `TasksScreen.onScanTask` seam. The shell
  connects it to the scanner (SFP-24, SFP-25), which adds one `source: ocr` task.
- D-039 allows completed-task metadata edits while repository transactions
  keep `status = completed`, the original `completedAt`, and
  `remainingMinutes = 0`. An untouched repeated-hour deadline keeps its exact
  stored UTC instant; changed ambiguous/nonexistent wall times are rejected.

- S11 opens the manual study log (S22) for an open task of an active course
  (SFP-38).

## Drafts (SFP-62, D-058)

S27, opened from the Tasks app bar: quick notes with a title and optional notes,
stored only on this phone. They are not tasks: no course, deadline or workload.

- `domain/task_draft.dart`, `data/task_draft_repository.dart` (contract),
  `data/sqlite_task_draft_repository.dart` and `data/task_draft_failure.dart`.
- The file and its schema version: `lib/core/services/local_database.dart`.
- `providers/task_draft_providers.dart`: `taskDraftsProvider` (invalidate
  `taskDraftsOf` to retry) and `taskDraftControllerProvider`.
- Every statement names the uid. A logout keeps the drafts for the next login.
- Tests use `memoryDatabase()` (real SQLite) or `FakeTaskDraftRepository` from
  `test/tasks/task_draft_test_support.dart`.

## Jira tasks touching this folder (key — owner — title)

- SFP-7 (SF-003) — M2 Abdallah ELSayed — Define shared student, course and task models/contracts
- SFP-16 (SF-012) — M2 Abdallah ELSayed — Implement academic task repository and transactional CRUD
- SFP-17 (SF-013) — M2 Abdallah ELSayed — Implement task list, details, forms, search and filters
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes
- SFP-39 (SF-035) — M2 Abdallah ELSayed — Harden task/course lifecycle and Firestore validation rules
- SFP-62 — M2 Abdallah ELSayed — Add on-device task drafts with SQLite (full CRUD)

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
