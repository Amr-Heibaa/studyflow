# feature: calendar

Recurring timetable, daily/weekly calendar, availability and overrides (FR-05; S13-S15).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (stable ID — role — title)

- SF-004 — M3 (Calendar, Availability & Notifications) — Define calendar, availability and settings contracts
- SF-014 — M3 (Calendar, Availability & Notifications) — Implement recurring timetable repository and class forms
- SF-015 — M3 (Calendar, Availability & Notifications) — Implement weekly availability and dated overrides
- SF-016 — M3 (Calendar, Availability & Notifications) — Implement daily detail and weekly academic calendar
- SF-030 — M3 (Calendar, Availability & Notifications) — Integrate missed-session and overdue notifications
- SF-034 — M1 (Team Lead / Core & Auth) — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and the Jira project (key pending).
