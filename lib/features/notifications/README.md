# feature: notifications

Local reminders, missed-session/overdue alerts, Android permissions (FR-08).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Reminders (SF-029, SFP-33, D-049)
- `domain/reminders.dart`: `buildReminders`, the pure rules for which reminders and alerts exist, when they fire and what they say. Nothing is stored.
- `data/reminder_scheduler.dart`: `ReminderScheduler` makes the phone match one student's plan. It is the only user of `LocalNotifications` (`lib/core/services/`) that sets or removes anything.
- `providers/reminder_providers.dart`: `reminderPlanProvider` (current plan from the live data), `reminderSyncProvider` (watched by `StudyFlowApp`: account changes, new plans, app resume, the permission question, and the `AccountGuard` for reminders), `notificationsAllowedProvider`, `remindersSupportedProvider`.
- `presentation/screens/notification_preferences_screen.dart`: S26, opened from S25. Saves go through `NotificationPreferencesController` and `editSettings` (D-046).

Rules to keep:
- **One account:** Android delivers reminders while the app is closed and sets them again after a restart. Only the signed-in student's may appear, so everything goes through `ReminderScheduler`.
  - **Two protections, both needed for a logout.** The channel: each account has its own notification channel, and only the current one's exists. Android drops a reminder without a channel, whether or not the app is running. Keep `channelAction: update`: the default creates the channel again when a reminder is due. The clean-up: after a power loss Android can have forgotten that the channel was deleted (SFP-57), so nothing may be left to show.
  - **Order of a logout:** delete the channel and check that it is gone, remove the reminders and check that none is left, sign out. The removal alone has at most 3 seconds (`reminderCleanUpLimit`); both steps together have the 10 seconds of every account change (`accountGuardLimit`), so a slow answer about the channel is not cut off after 3. If one of these fails or is late, there is no sign-out: the student stays signed in, gets the last reminders back and can try again (`lib/features/auth/README.md`). They come back only while it is certain that the same student is signed in. If that fails or is not confirmed, the student is told (`remindersNotRestored`); leaving or reopening the app tries again. If the app is killed before the sign-out, the student is still signed in and gets the reminders back at the next start.
  - **Before a login or registration** the same check runs, for a session that ended without a logout.
  - **Later clean-ups** at every account change, 30 seconds after it and when the app is hidden only keep the phone tidy.
  - **One step at a time:** a clean-up that ends late still ends before the reminders that are set again, and before the next attempt.
- **Backups:** `android/app/src/main/res/xml/` keeps the plugin's stored reminders out of Android backups, so a reinstall cannot bring back another student's.
- **A new account:** `reminderPlanProvider` reads nothing while `accountSetupProvider` runs, because the planner state does not exist before (SFP-38). If it fails, as in a start without a connection, the stored data still sets the reminders.
- **Loading or failed data changes nothing.** Reminders are removed only when loaded data says so.
- **Approximate:** no exact alarms (follow-up SFP-52). Never promise a delivery time or a maximum delay. Write the day and absolute times in the text ("Mon, 09:00–10:30"), never "in 15 minutes": it can appear late, even on another day.
- **Tests that start `StudyFlowApp`** override `localNotificationsProvider` with `FakeLocalNotifications`, or Android's permission question opens over the app. Only `notifications_emulator_test.dart` uses the real plugin.

## Missed-session and overdue alerts (SF-030, SFP-34, D-055)
- They are further kinds of `Reminder`, so everything above applies to them too: one account, no exact alarms, one ID per session or task.
- **Set in advance:** 15 minutes (`alertDelayMinutes`) after the end of each planned session and after each deadline. The student gets them with the app closed. The delay leaves time to log the session or complete the task, which removes the alert.
- **When they go,** also if already shown: the session is logged or cancelled, a new plan is accepted after it ended, its task has no work left; the task is completed, deleted or gets another deadline; the course is archived; the switch "Missed session and overdue task alerts" on S26 is off (`NotificationType.missedSession`, one switch for both).
- **Missed** is decided by `lib/features/planner/domain/missed_sessions.dart`, shared with the Planner, so an alert and the Planner's "You missed a study session" never disagree. Nothing is written (D-051). **Overdue** follows D-025.
- **Exams and quizzes** get no overdue alert: it would arrive during the exam. A missed study session for one is alerted.
- **A tap** opens the Planner tab (missed) or the Tasks tab (overdue), also when it starts the app. It is ignored unless its student is signed in. The Planner then offers the new plan itself (SF-026); only the student accepts it. Screens that are open stay open, so no input is lost: the tab is behind them. `MainActivity` drops an old tap when Android creates the app again, so the icon does not open that tab a second time. A new tap reaches the app separately and is never dropped.
- **Several at once:** Android groups two or more notifications of the app. If it could remove each of them by itself after a tap (`autoCancel`), a tap on the closed group would remove them all unread. So `autoCancel` is off for every reminder, and the app removes the tapped one (`ReminderScheduler.removeTapped`). For a class reminder that also sets next week's again.
- **The planner state is not waited for.** It gives nothing while a change made offline is not sent yet, and class and deadline reminders must go on without it.

### Known limits (follow-up SFP-55; timing SFP-52)

| Limit | When | Effect | Workaround |
|---|---|---|---|
| Force-stop | The app is force-stopped and opened again less than an hour after a class reminder was due | Android drops a force-stopped app's alarms. Opening the app sets them again, except that class: setting it earlier would drop one that Android delivers late. Next week's can be missing | Open the app again after that hour |
| Edited item | Its title or time changes after the reminder was due and before Android delivered it | That one reminder is not shown | None; the item stays in the app |
| Channel off | Only "Study reminders" is switched off in Android | Nothing is shown and S26 does not say so | Switch it on in Android |
| Phone was off | A reminder was due meanwhile | It appears after the restart, perhaps after the event. The text names the day | Dismiss it or open the app |
| App start | Hundreds of open items | The plugin rewrites its list once per reminder. With 300, a debug build skipped about 40 frames twice | None needed so far |
| App killed while saving | The process ends right after a reminder was set, before the plugin saved its list | The app cannot find that reminder any more. It is never shown to anyone else, but the same student can get it although the item was changed or deleted | Dismiss it |
| Power loss (SFP-57) | The phone loses power within about a third of a second after a logout | Confirmed: Android can bring the deleted channel back, and then lets that student's reminders through. A logout only succeeds after the app removed them, so none was shown in any trial with the app as it is; one was shown only with that removal switched off on purpose. Not proven for every phone | Open the app once |
| Session ended elsewhere (SFP-57) | The account is disabled, or its session revoked, while the app is closed | Its reminders continue until the app runs and Firebase refreshes the login, about once an hour while it is open | Open the app |
| Android does not answer | A clean-up never ends | Every logout fails until the app is started again. The student stays signed in | Close and open the app, or restart the phone |
| Failed logout | Reminders were already shown when it began | They do not come back; scheduled ones do | None; the items stay in the app |
| Missing channel looks like Android 7 | Android has not listed any channel since the app started, and does not create the student's | S26 says that the phone gets no reminders | None needed: the next plan, or leaving and opening the app, tries again |
| Still studying | The focus timer of a session runs more than 15 minutes past its planned end | The alert says that no study time is logged, which is true until the student finishes | Finish the timer: the alert goes |
| Closed group | Android groups two or more StudyFlow notifications, and the student taps the closed group | The app opens on Home, not on Planner or Tasks: Android makes the group and does not say what was tapped. All notifications stay | Open the group, then tap one |
| Tapped one stays a moment | The tap has to start the app | The notification goes when the app has the student's data, not at once | None needed |
| Another device | The student logs a session, completes a task or accepts a plan on another device while this phone's app is closed | Accepted limit (M1): Android runs no app code when it delivers, so this phone can still show the old alert | Open the app: it checks every alert at the start, on resume and whenever the student's data changes |
| Not seen yet | A session was planned or a deadline passed before this phone had the data | No alert is made afterwards. The Planner and the calendar show it | None needed |
| Android 7 | Always | No reminders: it has no channels to keep them to one account. S26 says so | None |

Also: other reminders follow a change made on another device in the same way, when the app is next opened. An app version from before SFP-33 removes `leadMinutes` when it saves settings; the default then applies.

## Jira tasks touching this folder (key — owner — title)

- SFP-33 (SF-029) — M3 Abdelrahman Selim — Implement reminder preferences and Android notifications
- SFP-34 (SF-030) — M3 Abdelrahman Selim — Integrate missed-session and overdue notifications
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
