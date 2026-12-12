# feature: tasks

Academic task CRUD with soft delete, search/filter, derived overdue (FR-04; S10-S12).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Implemented data layer (SFP-16)

- `data/firebase_task_repository.dart`: owner-scoped reactive task stream and
  transactional create, edit, soft-delete and complete operations.
- `data/task_repository_failure.dart`: typed failures with safe user-facing
  messages.
- Every task mutation increments `plannerState/current.inputRevision` in the
  same transaction. Edits preserve the latest stored study progress using
  D-036 and never trust a form's `remainingMinutes` or completed state.
- Editing requires an active target course. A task whose course was archived
  can only be edited by moving it to an active course; delete and complete
  remain available.
- `taskRepositoryProvider` is owned by SFP-17; SFP-16 does not add a provider.

## Jira tasks touching this folder (key — owner — title)

- SFP-7 (SF-003) — M2 Abdallah ELSayed — Define shared student, course and task models/contracts
- SFP-16 (SF-012) — M2 Abdallah ELSayed — Implement academic task repository and transactional CRUD
- SFP-17 (SF-013) — M2 Abdallah ELSayed — Implement task list, details, forms, search and filters
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes
- SFP-39 (SF-035) — M2 Abdallah ELSayed — Harden task/course lifecycle and Firestore validation rules

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
