# feature: settings

Study preferences, theme, notification preferences (FR-11; S25-S26).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Settings repository (SF-015, SFP-19)
- `data/firebase_settings_repository.dart`: `SettingsRepository` on Firestore (`settings/main`). One transaction per update; `inputRevision` is bumped only when session, break or daily-limit minutes change (D-029 f), not for theme or notifications. `watchSettings` emits defaults while the document is missing.
- `providers/settings_providers.dart`: `settingsRepositoryProvider` (watches `currentUidProvider`) and `userSettingsProvider` (SFP-48: one account's stream is `userSettingsOf`; invalidate that to retry). The settings controller of SF-023 must bind each save to one repository, and a stored theme must follow the same rule (`docs/ARCHITECTURE.md`). The settings screen (S25) is SF-023 and uses these.

## Jira tasks touching this folder (key — owner — title)

- SFP-8 (SF-004) — M3 Abdelrahman Selim — Define calendar, availability and settings contracts
- SFP-19 (SF-015) — M3 Abdelrahman Selim — Implement weekly availability and dated overrides
- SFP-27 (SF-023) — M5 George Bassem — Build settings and theme controls
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
