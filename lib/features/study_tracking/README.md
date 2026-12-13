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

## Jira tasks touching this folder (key — owner — title)

- SFP-10 (SF-006) — M5 George Bassem — Verify Android OCR and define study log contract
- SFP-26 (SF-022) — M5 George Bassem — Implement timer controller and manual study log input seam
- SFP-31 (SF-027) — M5 George Bassem — Implement idempotent study log and remaining workload transaction
- SFP-32 (SF-028) — M5 George Bassem — Integrate focus timer and manual logging with planned sessions
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
