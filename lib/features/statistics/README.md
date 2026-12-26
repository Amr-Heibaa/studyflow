# feature: statistics

Derived analytics from real logs/tasks/sessions (FR-10; S23).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Analytics handoff (D-040)

- SFP-35 (live owner M4 under D-S10; the original backlog role may show M2):
  course task progress is completed eligible tasks divided by all eligible
  tasks. **Implemented** in `domain/course_progress.dart` (`CourseProgress.of`):
  every task of the course that is not deleted is eligible; a course without
  tasks has `completion == null`, not 0 (D-P19). SFP-36 can reuse it.
- SFP-36 (M2): aggregate actual studied minutes exclusively from persisted
  `studyLogs.actualMinutes`; calculate completion metrics independently from
  `status == completed`.
- Keep actual study time, estimated/remaining workload and completion metrics
  visibly distinct. Never use `estimatedMinutes - remainingMinutes` as actual
  studied time, including for manually completed tasks.

## Jira tasks touching this folder (key — owner — title)

- SFP-35 (SF-031) — M4 Sayed Abdo — Implement course details and progress aggregation
- SFP-36 (SF-032) — M2 Abdallah ELSayed — Implement study statistics screen and derived analytics
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
