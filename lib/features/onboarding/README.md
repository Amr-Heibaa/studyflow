# feature: onboarding

First-time setup: profile, courses, weekly availability, preferences, skip option (S04).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (key — owner — title)

- SFP-14 (SF-010) — M3 Abdelrahman Selim — Implement profile and first-time setup flow
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.

## SF-010 first-time setup (SFP-14)
- `presentation/screens/first_time_setup_screen.dart` — S04, four steps from the V1.2 prototype: about you (name, optional university), courses (name + code, added to a local list and saved on Continue), weekly availability (a day switched on gets 18:00–21:00 on weekdays / 10:00–13:00 at the weekend; exact times later in S15), preferences (session/break/daily-limit chips). "Skip setup" on every step.
- `providers/onboarding_providers.dart` — `firstTimeSetupProvider` (read by `authStatusProvider`), `OnboardingController` (each step writes only what changed through the shared `StudentRepository`, `CourseRepository`, `AvailabilityRepository` and `SettingsRepository`; finish/skip sets only `onboardingCompleted`), `planningSetupProvider` (`PlanningSetupStatus`: plan generation needs study time; for SF-025 only — skipping setup blocks nothing else).
- `domain/setup_defaults.dart` — chip values, default day slot, course colours, course code rules (IDs come from `newDocumentId` in `lib/core/utils/document_id.dart`).
- Until SF-011 (SFP-15) provides the course repository, saving courses in setup shows a safe error; skip still works. Year of study from the prototype is not stored (no profile field; D-P14).
