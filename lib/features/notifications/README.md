# feature: notifications

Local reminders, missed-session/overdue alerts, Android permissions (FR-08).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (stable ID — role — title)

- SF-029 — M3 (Calendar, Availability & Notifications) — Implement reminder preferences and Android notifications
- SF-030 — M3 (Calendar, Availability & Notifications) — Integrate missed-session and overdue notifications
- SF-034 — M1 (Team Lead / Core & Auth) — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and the Jira project (key pending).
