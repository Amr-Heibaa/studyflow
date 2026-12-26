# feature: settings

Study preferences, theme, notification preferences (FR-11; S25-S26).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Settings repository (SF-015, SFP-19)
- `data/firebase_settings_repository.dart`: `SettingsRepository` on Firestore (`settings/main`). One transaction per update; `editSettings` changes only the given fields of the latest stored settings and is what screens should use (D-046); `updateSettings` replaces them all. `inputRevision` is bumped only when session, break or daily-limit minutes change (D-029 f), not for theme or notifications. `watchSettings` emits defaults while the document is missing.
- `providers/settings_providers.dart`: `settingsRepositoryProvider` (watches `currentUidProvider`) and `userSettingsProvider` (SFP-48: one account's stream is `userSettingsOf`; invalidate that to retry).

## Settings screen and theme (SF-023, SFP-27)
- `presentation/screens/settings_screen.dart`: S25, opened from Profile (S24). Theme, study preferences, study availability (S15), notifications and log out. If the settings cannot be read, an error with Retry replaces the page; log out always works.
- `providers/theme_providers.dart`: `themeModeProvider` (read by `StudyFlowApp`) is derived from the signed-in student's settings and is `ThemeMode.system` while signed out, loading or unreadable. Change it only with `ThemeController.select`: it shows the choice at once, saves one choice at a time so the last one wins, and goes back to the stored theme with a message if the save fails.
- `providers/study_preferences_controller.dart` and `presentation/widgets/study_preferences_sheet.dart`: session, break and daily limit. Only values the student picked are saved; the others follow the stored settings while the sheet is open.
- `notificationPreferencesScreenProvider` (in `settings_screen.dart`) is null, so S25 says "Not available yet". SFP-33 (S26) returns its screen there.

## Jira tasks touching this folder (key — owner — title)

- SFP-8 (SF-004) — M3 Abdelrahman Selim — Define calendar, availability and settings contracts
- SFP-19 (SF-015) — M3 Abdelrahman Selim — Implement weekly availability and dated overrides
- SFP-27 (SF-023) — M5 George Bassem — Build settings and theme controls
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
