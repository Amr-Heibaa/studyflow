# feature: settings

Study preferences, theme, notification preferences (FR-11; S25-S26).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (stable ID — role — title)

- SF-004 — M3 (Calendar, Availability & Notifications) — Define calendar, availability and settings contracts
- SF-015 — M3 (Calendar, Availability & Notifications) — Implement weekly availability and dated overrides
- SF-023 — M1 (Team Lead / Core & Auth) — Build settings and theme controls
- SF-034 — M1 (Team Lead / Core & Auth) — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and the Jira project (key pending).
