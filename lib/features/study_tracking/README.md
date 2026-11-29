# feature: study_tracking

Focus timer, manual log, idempotent workload transaction (FR-09; S18, S21-S22).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (stable ID — role — title)

- SF-006 — M5 (OCR & Study Tracking) — Verify Android OCR and define study log contract
- SF-022 — M5 (OCR & Study Tracking) — Implement timer controller and manual study log input seam
- SF-027 — M5 (OCR & Study Tracking) — Implement idempotent study log and remaining workload transaction
- SF-028 — M5 (OCR & Study Tracking) — Integrate focus timer and manual logging with planned sessions
- SF-034 — M1 (Team Lead / Core & Auth) — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and the Jira project (key pending).
