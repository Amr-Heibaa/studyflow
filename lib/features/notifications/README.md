# feature: notifications

Local reminders, missed-session/overdue alerts, Android permissions (FR-08).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Reminders (SF-029, SFP-33, D-049)
- `domain/reminders.dart`: `buildReminders`, the pure rules for which reminders exist, when they fire and what they say. Nothing is stored.
- `data/reminder_scheduler.dart`: `ReminderScheduler` makes the phone match one student's plan. It is the only user of `LocalNotifications` (`lib/core/services/`) that sets or removes anything.
- `providers/reminder_providers.dart`: `reminderPlanProvider` (current plan from the live data), `reminderSyncProvider` (watched by `StudyFlowApp`: account changes, new plans, app resume, the permission question, and the `AccountGuard` for reminders), `notificationsAllowedProvider`, `remindersSupportedProvider`.
- `presentation/screens/notification_preferences_screen.dart`: S26, opened from S25. Saves go through `NotificationPreferencesController` and `editSettings` (D-046).

Rules to keep:
- **One account:** Android delivers reminders while the app is closed and sets them again after a restart. Only the signed-in student's may appear, so everything goes through `ReminderScheduler`.
  - **The protection is the channel, not the clean-up.** Each account has its own notification channel, and only the current one's exists. Android drops a reminder without a channel, whether or not the app is running. Keep `channelAction: update`: the default creates the channel again when a reminder is due.
  - **Order of a logout:** delete the channel and check that it is gone, remove the reminders, sign out. If Android cannot confirm it in time, the student stays signed in and can try again (`lib/features/auth/README.md`). If the app is killed before the sign-out, the student is still signed in and gets the reminders back at the next start.
  - **Before a login or registration** the same check runs, for a session that ended without a logout.
  - **Clean-up** at every account change, again 30 seconds later and when the app is hidden only keeps the phone tidy.
- **Backups:** `android/app/src/main/res/xml/` keeps the plugin's stored reminders out of Android backups, so a reinstall cannot bring back another student's.
- **Loading or failed data changes nothing.** Reminders are removed only when loaded data says so.
- **Approximate:** no exact alarms (follow-up SFP-52). Never promise a delivery time or a maximum delay. Write the day and absolute times in the text ("Mon, 09:00–10:30"), never "in 15 minutes": it can appear late, even on another day.
- **Tests that start `StudyFlowApp`** override `localNotificationsProvider` with `FakeLocalNotifications`, or Android's permission question opens over the app. Only `notifications_emulator_test.dart` uses the real plugin.
- **SFP-34:** add missed-session and overdue alerts as further kinds of `Reminder` in `buildReminders`, and their switch on S26 (`NotificationType.missedSession` is already stored).

### Known limits (follow-up SFP-55; timing SFP-52)

| Limit | When | Effect | Workaround |
|---|---|---|---|
| Force-stop | The app is force-stopped and opened again less than an hour after a class reminder was due | Android drops a force-stopped app's alarms. Opening the app sets them again, except that class: setting it earlier would drop one that Android delivers late. Next week's can be missing | Open the app again after that hour |
| Edited item | Its title or time changes after the reminder was due and before Android delivered it | That one reminder is not shown | None; the item stays in the app |
| Channel off | Only "Study reminders" is switched off in Android | Nothing is shown and S26 does not say so | Switch it on in Android |
| Phone was off | A reminder was due meanwhile | It appears after the restart, perhaps after the event. The text names the day | Dismiss it or open the app |
| App start | Hundreds of open items | The plugin rewrites its list once per reminder. With 300, a debug build skipped about 40 frames twice | None needed so far |
| App killed while saving | The process ends right after a reminder was set, before the plugin saved its list | The app cannot find that reminder any more. It is never shown to anyone else, but the same student can get it although the item was changed or deleted | Dismiss it |
| Power loss (SFP-57) | The phone loses power within about a third of a second after a logout | Confirmed: Android can bring the deleted channel back, and then lets that student's reminders through. The app had already removed them in every trial, so none was shown. If that removal had failed too, one would appear (reproduced with the removal switched off) | Open the app once |
| Session ended elsewhere (SFP-57) | The account is disabled, or its session revoked, while the app is closed | Its reminders continue until the app runs and Firebase refreshes the login, about once an hour while it is open | Open the app |
| Android 7 | Always | No reminders: it has no channels to keep them to one account. S26 says so | None |

Also: a change made on another device reaches this phone when the app is next opened. Until then the old reminders continue. An app version from before SFP-33 removes `leadMinutes` when it saves settings; the default then applies.

## Jira tasks touching this folder (key — owner — title)

- SFP-33 (SF-029) — M3 Abdelrahman Selim — Implement reminder preferences and Android notifications
- SFP-34 (SF-030) — M3 Abdelrahman Selim — Integrate missed-session and overdue notifications
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
