# feature: planner

Pure Dart scheduling engine (domain/engine) + plan review/accept/move (FR-06; S15-S18).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (stable ID — role — title)

- SF-005 — M4 (Smart Planner & Engine) — Define planner domain interfaces and test fixtures
- SF-015 — M3 (Calendar, Availability & Notifications) — Implement weekly availability and dated overrides
- SF-017 — M4 (Smart Planner & Engine) — Implement free-time and conflict validation engine
- SF-018 — M4 (Smart Planner & Engine) — Implement hybrid scoring and deadline protection
- SF-019 — M4 (Smart Planner & Engine) — Implement initial pure Dart rolling study plan generator
- SF-024 — M4 (Smart Planner & Engine) — Implement atomic planner repository and proposal revision checks
- SF-025 — M4 (Smart Planner & Engine) — Implement planner screens, review and session move workflow
- SF-026 — M4 (Smart Planner & Engine) — Wire adaptive replanning triggers and regression tests
- SF-028 — M5 (OCR & Study Tracking) — Integrate focus timer and manual logging with planned sessions
- SF-034 — M1 (Team Lead / Core & Auth) — Integrate authentication, onboarding and all module routes
- SF-036 — M4 (Smart Planner & Engine) — Run full scheduling regression and edge-case QA

Live keys/status: `docs/planning/JIRA_MAPPING.json` and the Jira project (key pending).
