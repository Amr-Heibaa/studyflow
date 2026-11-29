# feature: tasks

Academic task CRUD with soft delete, search/filter, derived overdue (FR-04; S10-S12).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (stable ID — role — title)

- SF-003 — M2 (Academic Management & Analytics) — Define shared student, course and task models/contracts
- SF-012 — M2 (Academic Management & Analytics) — Implement academic task repository and transactional CRUD
- SF-013 — M2 (Academic Management & Analytics) — Implement task list, details, forms, search and filters
- SF-034 — M1 (Team Lead / Core & Auth) — Integrate authentication, onboarding and all module routes
- SF-035 — M2 (Academic Management & Analytics) — Harden task/course lifecycle and Firestore validation rules

Live keys/status: `docs/planning/JIRA_MAPPING.json` and the Jira project (key pending).
