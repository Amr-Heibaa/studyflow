# feature: auth

Email/password register, login, logout, auth state (FR-01; S01-S03).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (stable ID — role — title)

- SF-009 — M1 (Team Lead / Core & Auth) — Implement email registration, login and logout
- SF-010 — M1 (Team Lead / Core & Auth) — Implement profile and first-time setup flow
- SF-034 — M1 (Team Lead / Core & Auth) — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and the Jira project (key pending).
