# Foundation baseline handoff (SF-008 / SFP-12)

This page is where Sprint 1 starts. It lists who owns what, where each owner's code lives, and which shared contracts they build on. Rules are in `AGENTS.md`, setup is in `GETTING_STARTED.md`, and the per-task checklist is in `AI_TASK_WORKFLOW.md`. This page doesn't repeat them.

**Baseline:** `develop` at `c9d14dd` (PRs #4–#13), plus the SFP-12 reconciliation. The `develop` commit that contains the SFP-12 merge becomes the frozen baseline once that PR is merged and its CI passes. Until then, the foundation is **not frozen**.

## What the foundation contains (implemented)
| Area | Entry point | Contract / decision |
|---|---|---|
| Android scaffold, toolchain | `android/`, `.github/workflows/ci.yml` | Flutter 3.50.1, Dart 3.14.0, JDK 21, bytecode target 17 (D-031) |
| Firebase, emulators, rules | `lib/core/services/`, `firebase.json`, `firestore.rules`, `test/security/` | D-016…D-022; owner-only `/users/{uid}` |
| App shell, theme, auth seam | `lib/app/` (see `lib/app/README.md`), `lib/core/theme/`, `lib/core/widgets/` | D-010, D-011; tabs plug in via `shellDestinationsProvider`; auth only via `authStatusProvider` |
| Shared models | `lib/models/models.dart` (see `lib/models/README.md`) | UTC instants (D-024), overdue boundary (D-025), calendar/settings (D-029, D-030), study log IDs (D-032) |
| Repository interfaces | `lib/features/*/data/*_repository.dart`, `lib/features/planner/domain/planner_repository.dart` | `docs/ARCHITECTURE.md` › Repository / provider contracts |
| In-memory fakes | `test/models/fake_repositories.dart` (student, course, task), `test/models/calendar_fake_repositories.dart` (class, availability, settings), `test/study_tracking/fake_study_log_repository.dart` | Use them for UI and provider tests. Never use them as demo data |
| Planner contracts + fixtures | `lib/features/planner/domain/`, `test/planner/fixtures/` | Pure Dart; `StudyPreferences.fromSettings` (D-029) |
| Clock | `lib/core/utils/clock.dart` | `SystemClock` in the app, `FixedClock` in tests |
| OCR spike | `integration_test/ocr_smoke_test.dart`, `test/scanner/fixtures/`, `docs/spikes/SF-006_OCR_SPIKE.md` | D-027, D-033, D-034 (Latin-only, release R8 rules) |

**Not implemented yet** (owned by later tasks): every Firestore repository (SF-011, 012, 014, 015, 024, 027), a fake `PlannerRepository` (SF-024/SF-025), the planner engine (SF-017…019), and all feature screens.

## Sprint 1 by owner (Jira assignee; live status in Jira)
| Owner | Task (blocked by) | Start in | Builds on |
|---|---|---|---|
| M1 Amr Heiba | SFP-13 SF-009 auth (SFP-12) | `lib/features/auth/`, `lib/app/auth_gate.dart` | `authStatusProvider`, Firebase bootstrap |
| M2 Abdallah ELSayed | SFP-15 SF-011 courses (SFP-12) → SFP-16 SF-012 tasks (SFP-15) → SFP-17 SF-013 task UI (SFP-16) | `lib/features/courses/`, `lib/features/tasks/` | `Course`, `AcademicTask`, `CourseRepository`, `TaskRepository` + fakes |
| M3 Abdelrahman Selim | SFP-19 SF-015 availability (SFP-12), SFP-18 SF-014 timetable (SFP-12, SFP-15), SFP-14 SF-010 profile (SFP-13), SFP-20 SF-016 calendar (SFP-17/18/19) | `lib/features/calendar/`, `lib/features/onboarding/`, `lib/features/profile/` | `TimetableClass`, `StudyAvailability`, `AvailabilityOverride`, `LocalDate`, `MinuteRange`, their repositories + fakes |
| M4 Sayed Abdo | SFP-21 SF-017 free time (SFP-12) → SFP-22 SF-018 scoring → SFP-23 SF-019 generator | `lib/features/planner/domain/engine/` | `PlanInput`, `PlannerEngine`, fixtures, TC-01…18 (`SCHEDULING_ENGINE.md`) |
| M5 George Bassem | SFP-24 SF-020 OCR (SFP-12), SFP-26 SF-022 timer (SFP-12), SFP-25 SF-021 parser (SFP-24, SFP-16), SFP-27 SF-023 settings (SFP-19, SFP-13) | `lib/features/scanner/`, `lib/features/study_tracking/`, `lib/features/settings/` | OCR fixtures, `StudyLog`, `StudyLogRepository` + fake, `UserSettings`, `SettingsRepository` + fake |

Every task in the table except SFP-13, 15, 19, 21, 24 and 26 also waits for another Sprint 1 task. Check the "blocked by" items in Jira before you start.

## Open items that downstream owners must respect
- **Planner time zone (SF-017, SF-024):** shared models hold UTC instants. Planner inputs are wall-clock times in the student's zone. The conversion belongs in the planner repository, and the time-zone package has not been chosen yet (see `ARCHITECTURE.md` › Planner contracts). Adding a package needs a decision entry.
- **`StudySession` / `PlannerState`:** plain data for now. SF-024 adds validation, UTC normalization and Firestore mapping.
- **Study log idempotency:** D-032 is the ID contract only. SF-027 implements and tests the transaction.
- **Rules hardening:** field validation, no hard delete, and create-only `studyLogs` belong to SF-035. The rules tests are not in CI yet.
- **Release-mode OCR:** the release APK builds with the D-034 R8 rules, and SF-020 (SFP-24) ran OCR in a minified release build with a temporary entry point on the Android Emulator (see `docs/STATUS.md`). Running the normal release app end to end belongs to SF-041 (SFP-45).
- **Planner engine tests:** TC-01…18 in `test/planner/planner_engine_test.dart` are skipped until SF-017…019. A skipped test is not a pass.
- **Font:** the Inter delivery decision (D-P05) is deferred. The temporary platform font (D-010) stays.

## How to start your next task
1. Wait until SFP-12 is Done in Jira and its PR is merged into `develop`.
2. Make sure every "blocked by" task of yours is Done in Jira and merged.
3. Follow `AI_TASK_WORKFLOW.md` §2. Create the branch `feature/SFP-<n>-slug` from the latest `develop`.
4. Before you open the PR, run `dart format --output=none --set-exit-if-changed .`, `flutter analyze` and `flutter test`. Also run the rules tests (`GETTING_STARTED.md` §5.4) if you touch `firestore.rules`.
5. A change to a shared model, interface, dependency or navigation needs a `DECISIONS.md` entry and the lead's review first.

_This page documents readiness. It does not record that any owner has confirmed it; owners confirm on their first Sprint 1 task or in the SFP-12 review._
