# feature: courses

Course CRUD, archive/restore, details and progress (FR-03; S06-S09).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (key — owner — title)

- SFP-7 (SF-003) — M2 Abdallah ELSayed — Define shared student, course and task models/contracts
- SFP-15 (SF-011) — M2 Abdallah ELSayed — Implement course repository and management screens
- SFP-35 (SF-031) — M4 Sayed Abdo — Implement course details and progress aggregation
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
