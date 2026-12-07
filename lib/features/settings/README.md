# feature: settings

Study preferences, theme, notification preferences (FR-11; S25-S26).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (key — owner — title)

- SFP-8 (SF-004) — M3 Abdelrahman Selim — Define calendar, availability and settings contracts
- SFP-19 (SF-015) — M3 Abdelrahman Selim — Implement weekly availability and dated overrides
- SFP-27 (SF-023) — M5 George Bassem — Build settings and theme controls
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
