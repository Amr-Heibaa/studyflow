# feature: calendar

Recurring timetable, daily/weekly calendar, availability and overrides (FR-05; S13-S15).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (key — owner — title)

- SFP-8 (SF-004) — M3 Abdelrahman Selim — Define calendar, availability and settings contracts
- SFP-18 (SF-014) — M3 Abdelrahman Selim — Implement recurring timetable repository and class forms
- SFP-19 (SF-015) — M3 Abdelrahman Selim — Implement weekly availability and dated overrides
- SFP-20 (SF-016) — M3 Abdelrahman Selim — Implement daily detail and weekly academic calendar
- SFP-34 (SF-030) — M3 Abdelrahman Selim — Integrate missed-session and overdue notifications
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
