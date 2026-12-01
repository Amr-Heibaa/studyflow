# feature: dashboard

Today classes, deadlines, overdue, next session, progress, quick actions (FR-02; S05).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (key — owner — title)

- SFP-37 (SF-033) — M5 George Bassem — Implement reactive student dashboard and navigation shortcuts
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project STF.
