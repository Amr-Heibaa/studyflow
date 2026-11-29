# feature: courses

Course CRUD, archive/restore, details and progress (FR-03; S06-S09).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (stable ID — role — title)

- SF-003 — M2 (Academic Management & Analytics) — Define shared student, course and task models/contracts
- SF-011 — M2 (Academic Management & Analytics) — Implement course repository and management screens
- SF-031 — M2 (Academic Management & Analytics) — Implement course details and progress aggregation
- SF-034 — M1 (Team Lead / Core & Auth) — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and the Jira project (key pending).
