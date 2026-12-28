# StudyFlow — Architecture

Flutter/Dart, Android first. **Feature-first lightweight MVVM + Repository pattern** with **Riverpod 3**.

## Layers and dependency direction
```
presentation (screens, widgets)
      │ ref.watch / ref.read
      ▼
providers (Riverpod providers, Notifier/AsyncNotifier controllers)
      │
      ▼
data (repositories: Firestore/Auth/ML Kit/notifications adapters)   domain (pure Dart logic, e.g. planner engine, OCR parser)
      │                                                                 ▲
      └──────────── both depend on ─────────► lib/models (pure shared models & enums)
```
- UI → Riverpod controller → repository/service. **No Firestore, Auth or plugin calls in widgets.**
- Repositories map Firestore `Timestamp` ⇄ UTC `DateTime`, own validation, batching and transactions, and are scoped to the authenticated UID (D-024).
- `domain/` code (planner engine, OCR parser, statistics calculations) is pure Dart with injected inputs/clock so it is unit-testable without Flutter.
- **One student's data never reaches another account (SF-009, SFP-48, D-044).** Watching `currentUidProvider` closes the old stream but does not remove its last value: Riverpod copies it into the rebuilt provider's loading and error states. `ref.invalidate` does the same, and `autoDispose` does not help while something listens. So:
  - **Stored data:** the stream lives in an auto-disposed family keyed by the account's repository (`coursesOf`, `tasksOf`, `studentProfileOf`, …). The public provider (`coursesProvider`, …) is a plain `Provider<AsyncValue<T>>` built with `watchAccountData` (`lib/core/utils/account_data.dart`). Another account has another repository, so it gets an entry that never held anyone else's data. Combine loaded data with `combineAccountData`, not with a `FutureProvider`.
  - **Retry:** invalidate the family (`ref.invalidate(coursesOf)`). Invalidating the public provider reads nothing.
  - **Saves:** a controller watches `currentUidProvider`, reads its repository **before** the first `await`, reads further data with `readAccountData(ref, coursesOf(repository).future)` and writes to that same repository. It keeps `final ref = this.ref;` and checks `ref.mounted` before setting state, so a late result cannot reach the next account.
  - **Screens:** `MaterialApp` is keyed by the uid, so routes, dialogs and form input end with the session.
  - Refreshing within one account still shows the previous value while loading. The key is the uid, so a token refresh or a profile change never resets navigation or form input.
  - **Who owns a write:** a repository's paths are fixed to the uid it was created for (`/users/{uid}/…`), and a save keeps the repository it started with, so it can only reach its own account. The security rules also reject any write to its path under another account. After a sign-out there is no repository at all, so a late tap writes nothing. A new account can only sign in on the login form, which appears once the previous screens are gone.
  - **Scan review (S20):** `TaskReviewController` keeps its own guard. It resolves the repository before its first `await`, uses that one for the follow-up edit too, and drops a result once the uid has changed. After A → B → A it could not tell an old save of A from a new one, but by then the screen and its auto-disposed controller are gone.
- Repository `watch…` methods transform the `snapshots()` stream (`map`, `transform`), so cancelling them cancels the Firestore listener at once. Do not wrap it in an `async*` generator with `await for`: a cancelled generator keeps the listener until its next event, and an error then is uncaught (SFP-46).

## Moving to account-keyed providers (SFP-48, D-044)
Watching `currentUidProvider` alone does **not** isolate accounts. The public names below stay and `ref.watch(...)` still gives an `AsyncValue`, so ordinary screens need no change. What changes:

| Before | Now |
|---|---|
| `final x = StreamProvider((ref) => ref.watch(xRepositoryProvider).watch…())` | `xOf = StreamProvider.autoDispose.family<T, XRepository>((ref, r) => r.watch…())` plus `x = Provider.autoDispose<AsyncValue<T>>((ref) => watchAccountData(ref, xRepositoryProvider, xOf.call))` |
| `await ref.read(coursesProvider.future)` in a controller | read the repository first, then `await readAccountData(ref, coursesOf(repository).future)`, and write to that same repository |
| `await ref.watch(weeklyAvailabilityProvider.future)` in a derived provider | a plain `Provider<AsyncValue<T>>` that watches the public providers and returns `combineAccountData([...], () => …)` |
| `ref.invalidate(coursesProvider)` / `ref.refresh(...)` | `ref.invalidate(coursesOf)`; the old form compiles but reads nothing |
| `if (ref.mounted)` / `this.ref` after an `await` in a controller | `final ref = this.ref;` before the first `await`, then check `ref.mounted` |
| Test: `coursesProvider.overrideWith((ref) => Stream.value(…))` | override the repository, or `coursesProvider.overrideWithValue(AsyncData(…))` |
| Test: `container.read(coursesProvider.future)` | `container.listen(coursesProvider, (_, _) {})` to keep it alive, `await pumpEventQueue()`, then `container.read(coursesProvider).requireValue` |

| Public provider | One account's stream (retry this) |
|---|---|
| `studentProfileProvider` | `studentProfileOf` |
| `userSettingsProvider` | `userSettingsOf` |
| `timetableClassesProvider` | `timetableClassesOf` |
| `weeklyAvailabilityProvider` | `weeklyAvailabilityOf` |
| `upcomingOverridesProvider`, `plannerHorizonOverridesProvider`, `calendarOverridesProvider(weekStart)` | `availabilityOverridesOf` |
| `coursesProvider` | `coursesOf` |
| `archivedCoursesProvider`, `taskCoursesProvider` | `allCoursesOf` |
| `tasksProvider` | `tasksOf` |
| `taskDraftsProvider` | `taskDraftsOf` (a future; the controller reads it again after each change) |
| `planningSetupProvider`, `plannerAvailabilityInputProvider`, `plannerViewProvider` (retry with `retryPlannerView`), `courseDetailsProvider(courseId)` (retry with `retryCourseDetails`) | derived: retry the sources |

What the next tasks need:

| Task | Requirement |
|---|---|
| SFP-27 (SF-023) settings, theme | **Done.** `themeModeProvider` (`lib/features/settings/providers/theme_providers.dart`) is derived from `userSettingsProvider` and the choice being saved; it is `system` while signed out, loading or unreadable. Saves use `editSettings` on one repository |
| SFP-28 (SF-024) planner repository | `calendarSessionsProvider(window)` keeps its name, key and `AsyncValue<List<StudySession>>`, but must become a `Provider` over a family keyed by repository **and** window. A `StreamProvider` that only watches the repository would show A's sessions to B. Its override in `test/calendar/calendar_screen_test.dart` changes with it, and the calendar's Retry must invalidate the new family too. Implemented by SF-024: `studySessionsOf((repository: repository, window: window))` is shared by `studySessionsProvider(window)` and `calendarSessionsProvider(window)`; `plannerStateOf(repository)` backs `plannerStateProvider`. Retry invalidates those families. The calendar uses `combineAccountData`; generate, move and accept capture one repository and discard late results |
| SFP-29 (SF-025) planner screens | Read `plannerAvailabilityInputProvider` as an `AsyncValue` (no `.future`). An unaccepted proposal is student data: keep it in a controller that watches `currentUidProvider`. Retry the source families |
| SFP-30 (SF-026) replanning | A replan started for A must read and write through A's repositories only and drop its result after a switch |
| SFP-31 (SF-027) study logs | Key log streams by repository. `StudyLogController` and `FocusTimerController` already bind a save to one account; keep that when the transaction repository replaces the in-memory one. Implemented by SF-027: `studyLogsOf(repository)` backs `studyLogsProvider` (in `test/account_isolation/`); both controllers read `studyLogRepositoryProvider` before their first `await` and drop late results |
| SFP-33 (SF-029) notifications | **Done.** Scheduled reminders live outside Riverpod. `reminderSyncProvider` (watched by `StudyFlowApp`) passes each account change and the current `reminderPlanProvider` to `ReminderScheduler`, which removes everything of the previous account first (D-049). Whatever keeps student data outside the app adds an `AccountGuard` to `accountGuardsProvider`: `AuthController` waits for it, at most 10 seconds, before every logout, login and registration, and changes nothing if it fails. A guard also removes what the signed-in account left, and puts it back if the change fails. Never call `AuthRepository` directly for these. Add new kinds of reminders to `buildReminders`; never call the plugin directly |
| SFP-36, SFP-37 (SF-032, SF-033) statistics, dashboard | Derive with `combineAccountData`. Course progress and study time come from `CourseProgress.of` (D-050, `lib/features/statistics/README.md`). Home only combines existing providers (D-054, `lib/features/dashboard/README.md`) |
| SFP-38 (SF-034) route integration | Keep routes inside the keyed `MaterialApp`. No `GlobalKey<NavigatorState>`, overlay or router that outlives it; one that does must be reset per uid. **Done:** no such object exists. Providers that run outside the auth gate wait while `accountSetupProvider(uid)` runs (`lib/app/README.md`) |

## Folder tree
```
lib/
  main.dart                      # ProviderScope + app (Firebase init added by SF-002)
  app/                           # studyflow_app.dart, auth_gate.dart, navigation shell (SF-007/009/034)
  core/
    theme/                       # Material 3 light/dark, ThemeExtension for semantic colours (SF-007/023)
    constants/  utils/           # incl. Clock abstraction for injected time
    errors/                      # typed failures surfaced to UI
    services/                    # Firebase bootstrap (SF-002), notification service (SF-029)
    widgets/                     # shared components (SF-007)
  models/                        # shared pure models/enums (SF-003/004/005/006)
  features/
    auth/ scanner/ settings/ dashboard/                             # M1
    courses/ tasks/ statistics/   (+ planner/data repository SF-024) # M2
    onboarding/ profile/ calendar/ notifications/                   # M3
    planner/   (domain/engine/ = pure scheduling engine)            # M4
    study_tracking/                                                 # M5
      each: data/ domain/ providers/ presentation/screens/ presentation/widgets/   (only what is needed)
test/                            # mirrors lib/: test/models, test/planner, test/tasks, test/security …
integration_test/                # end-to-end flows on emulator/device
docs/                            # specs, plans, design reference, planning snapshot
```
Each `lib/features/<name>/README.md` lists the Jira tasks that touch it.

## Repository / provider contracts
Signatures are defined **once** in shared code by the Sprint 0 contract tasks and reviewed in SF-008. Each repository has an abstract interface (for mocks) and a Firestore implementation.

| Repository | Operations | Contract task |
|---|---|---|
| AuthRepository | register, login, logout, watchAuthState | SF-002 / SF-009 |
| StudentRepository | watchProfile, updateProfile | SF-003 |
| CourseRepository | watchCourses, add, update, archive, restore | SF-003 |
| TaskRepository | watchTasks, add, update, delete (soft), complete | SF-003 |
| ClassRepository | watchClasses, add, update, delete | SF-004 |
| AvailabilityRepository | watchAvailability, watchOverrides, updateWeekly, saveOverride, deleteOverride | SF-004 |
| SettingsRepository | watchSettings, updateSettings, editSettings (D-046) | SF-004, SF-023 |
| PlannerRepository | watchSessions, acceptPlan, moveSession, unpinSession | SF-005 |
| StudyLogRepository | watchLogs, recordStudySession | SF-006 |
| TaskDraftRepository | list, add, update, delete (SQLite, D-058) | SFP-62 |

Providers: auth state, profile, courses, tasks, classes, availability, settings, studySessions, studyLogs, plannerState; controllers for planner, scanner, timer; derived providers for dashboard and statistics. Every mutation that affects planning bumps `inputRevision` atomically inside the repository (see `DATABASE_DESIGN.md`).

### Planner contracts (SF-005)
- `lib/core/utils/clock.dart`: `Clock` (`SystemClock` in the app, `FixedClock` in tests).
- `lib/models/` (exported from `models.dart`): `StudySession` + `SessionStatus`, `PlannerState`, and the shared `LocalDate` / `MinuteRange` (D-029).
- `lib/features/planner/domain/`: `TimeSlot` and the `LocalDate.startOfDay` / `MinuteRange.on(date)` helpers, re-exporting the shared `LocalDate`/`MinuteRange` (`time_slot.dart`; no planner copies since SF-008); `PlanInput`, `PlanTask`, `PlanLevel`, `ClassSlot`, `WeeklyAvailability`, `DateOverride`, `LoggedStudy`, `StudyPreferences` (`planner_input.dart`); `PlanResult`, `ProposedSession`, `PlanWarning`, `PlanWarningType` (`plan_result.dart`); `PlannerEngine.generatePlan` (`planner_engine.dart`); `PlannerRepository`, `PlanProposal`, `StaleProposalException`, `InvalidMoveException` (`planner_repository.dart`).
- `PlanTask`, `ClassSlot`, `PlanLevel` etc. are planner-side views: the planner repository (SF-024) maps the shared models of SF-003/SF-004/SF-006 into them. `StudyPreferences` is only built with `StudyPreferences.fromSettings(UserSettings)` and never stored (D-029). Fixtures: `test/planner/fixtures/`.
- Time semantics (D-024, D-037, D-042): shared models persist UTC instants. The planner repository projects instants into the student profile IANA zone using the existing time-zone service; the pure engine works with calendar wall-clock fields encoded as UTC-shaped values, not actual UTC instants. Convert back strictly before persisting; ambiguous/nonexistent wall times and duration-changing DST crossings are rejected. An exclusive midnight endpoint (endMinute = 1440) is valid; it is never a valid start.

## Navigation
`MaterialApp` + Material 3 `NavigationBar` + `IndexedStack` for the 5 tabs; `Navigator.push` for secondary screens. No routing package unless approved in `DECISIONS.md`. Implemented in SF-007: tab root screens are registered in `shellDestinationsProvider` (`lib/app/shell_destinations.dart`), the selected tab is `shellTabProvider`, and navigation reads auth only through `authStatusProvider` (`lib/app/auth_gate.dart`). Rules for new screens: `lib/app/README.md`; every view and its entry points: `docs/INTEGRATION_HANDOFF.md`. Shared loading/empty/error/confirm widgets: `lib/core/widgets/README.md`.

## Dependencies
In `pubspec.yaml` (foundation baseline): `flutter_riverpod ^3.0.0`, `material_ui ^1.11.1` (Material widgets; Flutter 3.47+ no longer ships them in `package:flutter/material.dart`), `firebase_core ^5.2.0`, `firebase_auth ^7.1.0`, `cloud_firestore ^7.2.0` (D-018), `google_mlkit_text_recognition ^1.0.3`, `image_picker ^1.2.4` (D-033); dev: `flutter_lints ^6.0.0`, `integration_test` (SDK, D-033).
Proposed, added by the owning task after verifying versions against the pinned Flutter SDK: `intl`, `uuid`; optional `fl_chart` (SF-032), `google_fonts`. Every addition: commit `pubspec.lock`, note Android `minSdk` impact, add a `DECISIONS.md` line.

SFP-33 adds `flutter_local_notifications 22.3.3` (exact version) and `desugar_jdk_libs` 2.1.4 under D-049; `minSdk` and `compileSdk` are unchanged.

SFP-62 adds `sqflite ^2.4.8` and, for tests only, `sqflite_common_ffi ^2.4.8` under D-058; `minSdk` and `compileSdk` are unchanged.

SFP-17 adds `timezone ^0.11.2` under D-037. The IANA database is initialized
once in `main.dart`; `lib/core/utils/time_zone_converter.dart` is the shared
profile-zone conversion seam for task, calendar, planner and scanner code.
`TimeZoneConverter.isKnown` tells whether it can convert dates in a zone (D-057).
`flutter_timezone` remains unapproved/not added and device-zone detection is
not part of SFP-17.

## Versioning
- App version in `pubspec.yaml` (`0.1.0+1` foundation). Bump minor per sprint release PR to `main`, build number per APK.
- Schema version tracked in `DATABASE_DESIGN.md`; breaking schema changes require a decision entry.
- Flutter SDK pinned in `.github/workflows/ci.yml` (`FLUTTER_VERSION`) and `docs/GETTING_STARTED.md`.

## Firebase
Firebase Emulator for development and tests; shared cloud project `studyflow-miu` for integration/demo (D-012, D-013). No service-account keys or tokens in Git. Client config (`firebase_options.dart`, `google-services.json`, `firebase.json`, `.firebaserc`, rules, indexes) is committed (D-016). Startup: `lib/core/services/firebase_bootstrap.dart` initialises Firebase and, in debug/profile, points Auth and Firestore at the emulators explicitly (backend chosen by `firebase_environment.dart`); repositories get instances from `firebaseAuthProvider` / `firestoreProvider`, never `FirebaseAuth.instance` / `FirebaseFirestore.instance` directly. Setup and commands: `GETTING_STARTED.md` section 5.
