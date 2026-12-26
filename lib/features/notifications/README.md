# feature: notifications

Local reminders, missed-session/overdue alerts, Android permissions (FR-08).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Handoff from SFP-27 to SFP-33 (S26)
S25 shows "Notification preferences: Not available yet". That entry waits for SFP-33; it is not finished navigation.

- **Open S26 from S25:** `notificationPreferencesScreenProvider` (`lib/features/settings/presentation/screens/settings_screen.dart`) is a `Provider<WidgetBuilder?>` that returns null. Return the S26 builder there; the entry then becomes active. The S25 test "notifications are marked unavailable until SFP-33" changes with it.
- **Ownership:** all settings live in one document, `users/{uid}/settings/main`, with one model (`UserSettings`) and one repository (`SettingsRepository`). Do not add another document, repository or local copy.
- **Read:** `userSettingsProvider`. Show a value if there is one, else an error with Retry, else loading. Retry is `ref.invalidate(userSettingsOf)`.
- **Save:** `editSettings((current) => current.copyWith(notifications: …))` (D-046). Build the new value from `current`, never from the value on screen, because the change can run again on fresher data. A save fails without a connection; it is not queued.
- **Planning revision:** a notification or theme change does not raise `inputRevision`; only session, break and daily limit do (D-029 f).
- **Account switching (D-044):** read the repository once, before the first `await`; keep `final ref = this.ref` and drop the result when `ref.mounted` is false. Add new providers and saves to `test/account_isolation/`. Scheduled reminders live outside Riverpod, so cancel them at sign-out.
- **Adding lead times:** a save writes the whole document from the model, so an app version that does not know a new field removes it. Extend the model and schema first, with M1's approval.

## Jira tasks touching this folder (key — owner — title)

- SFP-33 (SF-029) — M3 Abdelrahman Selim — Implement reminder preferences and Android notifications
- SFP-34 (SF-030) — M3 Abdelrahman Selim — Integrate missed-session and overdue notifications
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
