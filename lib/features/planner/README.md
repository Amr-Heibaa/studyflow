# feature: planner

Pure Dart scheduling engine (domain/engine) + plan review/accept/move (FR-06; S15-S18).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Availability input (SF-015, SFP-19)
`presentation/planner_availability_input.dart`: `plannerAvailabilityInputProvider` gives the next planning run the stored weekly availability (`WeeklyAvailability`), the overrides inside the seven-day horizon (`Map<LocalDate, DateOverride>`, `null` = weekly applies, `[]` = unavailable) and `StudyPreferences.fromSettings(settings/main)`, unchanged. Pure mappers: `toWeeklyAvailability`, `toDateOverrides`.

`presentation/planner_class_input.dart` (SF-014): `plannerClassSlotsProvider` gives the stored weekly classes as `ClassSlot`s (ISO weekday + local minutes), leaving out classes of archived courses; it updates on every class change. Pure mapper: `toClassSlots`.

## Jira tasks touching this folder (key — owner — title)

- SFP-9 (SF-005) — M4 Sayed Abdo — Define planner domain interfaces and test fixtures
- SFP-19 (SF-015) — M3 Abdelrahman Selim — Implement weekly availability and dated overrides
- SFP-21 (SF-017) — M4 Sayed Abdo — Implement free-time and conflict validation engine
- SFP-22 (SF-018) — M4 Sayed Abdo — Implement hybrid scoring and deadline protection
- SFP-23 (SF-019) — M4 Sayed Abdo — Implement initial pure Dart rolling study plan generator
- SFP-28 (SF-024) — M2 Abdallah ELSayed — Implement atomic planner repository and proposal revision checks
- SFP-29 (SF-025) — M4 Sayed Abdo — Implement planner screens, review and session move workflow
- SFP-30 (SF-026) — M4 Sayed Abdo — Wire adaptive replanning triggers and regression tests
- SFP-32 (SF-028) — M5 George Bassem — Integrate focus timer and manual logging with planned sessions
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes
- SFP-40 (SF-036) — M4 Sayed Abdo — Run full scheduling regression and edge-case QA

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
