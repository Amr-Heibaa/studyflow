# feature: statistics

Derived analytics from real logs/tasks/sessions (FR-10; S23).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (key — owner — title)

- SFP-35 (SF-031) — M4 Sayed Abdo — Implement course details and progress aggregation
- SFP-36 (SF-032) — M2 Abdallah ELSayed — Implement study statistics screen and derived analytics
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project STF.
