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
- On logout/account switch, user-scoped providers are rebuilt and their streams closed (SF-009): every provider holding one student's data watches `currentUidProvider` (`lib/features/auth/providers/auth_providers.dart`).
- Repository `watch…` methods transform the `snapshots()` stream (`map`, `transform`), so cancelling them cancels the Firestore listener at once. Do not wrap it in an `async*` generator with `await for`: a cancelled generator keeps the listener until its next event, and an error then is uncaught (SFP-46).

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
    auth/                                                           # M1
    courses/ tasks/ statistics/   (+ planner/data repository SF-024) # M2
    onboarding/ profile/ calendar/ notifications/                   # M3
    planner/   (domain/engine/ = pure scheduling engine)            # M4
    scanner/ study_tracking/ settings/ dashboard/                   # M5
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
| SettingsRepository | watchSettings, updateSettings | SF-004 |
| PlannerRepository | watchSessions, acceptPlan, moveSession | SF-005 |
| StudyLogRepository | watchLogs, recordStudySession | SF-006 |

Providers: auth state, profile, courses, tasks, classes, availability, settings, studySessions, studyLogs, plannerState; controllers for planner, scanner, timer; derived providers for dashboard and statistics. Every mutation that affects planning bumps `inputRevision` atomically inside the repository (see `DATABASE_DESIGN.md`).

### Planner contracts (SF-005)
- `lib/core/utils/clock.dart`: `Clock` (`SystemClock` in the app, `FixedClock` in tests).
- `lib/models/` (exported from `models.dart`): `StudySession` + `SessionStatus`, `PlannerState`, and the shared `LocalDate` / `MinuteRange` (D-029).
- `lib/features/planner/domain/`: `TimeSlot` and the `LocalDate.startOfDay` / `MinuteRange.on(date)` helpers, re-exporting the shared `LocalDate`/`MinuteRange` (`time_slot.dart`; no planner copies since SF-008); `PlanInput`, `PlanTask`, `PlanLevel`, `ClassSlot`, `WeeklyAvailability`, `DateOverride`, `LoggedStudy`, `StudyPreferences` (`planner_input.dart`); `PlanResult`, `ProposedSession`, `PlanWarning`, `PlanWarningType` (`plan_result.dart`); `PlannerEngine.generatePlan` (`planner_engine.dart`); `PlannerRepository`, `PlanProposal`, `StaleProposalException`, `InvalidMoveException` (`planner_repository.dart`).
- `PlanTask`, `ClassSlot`, `PlanLevel` etc. are planner-side views: the planner repository (SF-024) maps the shared models of SF-003/SF-004/SF-006 into them. `StudyPreferences` is only built with `StudyPreferences.fromSettings(UserSettings)` and never stored (D-029). Fixtures: `test/planner/fixtures/`.
- Time semantics (D-024, D-037, D-042): shared models persist UTC instants. The planner repository projects instants into the student profile IANA zone using the existing time-zone service; the pure engine works with calendar wall-clock fields encoded as UTC-shaped values, not actual UTC instants. Convert back strictly before persisting; ambiguous/nonexistent wall times and duration-changing DST crossings are rejected. An exclusive midnight endpoint (endMinute = 1440) is valid; it is never a valid start.

## Navigation
`MaterialApp` + Material 3 `NavigationBar` + `IndexedStack` for the 5 tabs; `Navigator.push` for secondary screens. No routing package unless approved in `DECISIONS.md`. Implemented in SF-007: tab root screens are registered in `shellDestinationsProvider` (`lib/app/shell_destinations.dart`), the selected tab is `shellTabProvider`, and navigation reads auth only through `authStatusProvider` (`lib/app/auth_gate.dart`). How to plug in a tab screen: `lib/app/README.md`. Shared loading/empty/error/confirm widgets: `lib/core/widgets/README.md`.

## Dependencies
In `pubspec.yaml` (foundation baseline): `flutter_riverpod ^3.0.0`, `material_ui ^1.11.1` (Material widgets; Flutter 3.47+ no longer ships them in `package:flutter/material.dart`), `firebase_core ^5.2.0`, `firebase_auth ^7.1.0`, `cloud_firestore ^7.2.0` (D-018), `google_mlkit_text_recognition ^1.0.3`, `image_picker ^1.2.4` (D-033); dev: `flutter_lints ^6.0.0`, `integration_test` (SDK, D-033).
Proposed, added by the owning task after verifying versions against the pinned Flutter SDK: `flutter_local_notifications`, `flutter_timezone` (SF-029), `intl`, `uuid`; optional `fl_chart` (SF-032), `google_fonts`. Every addition: commit `pubspec.lock`, note Android `minSdk` impact, add a `DECISIONS.md` line.

SFP-17 adds `timezone ^0.11.2` under D-037. The IANA database is initialized
once in `main.dart`; `lib/core/utils/time_zone_converter.dart` is the shared
profile-zone conversion seam for task, calendar, planner and scanner code.
`flutter_timezone` remains unapproved/not added and device-zone detection is
not part of SFP-17.

## Versioning
- App version in `pubspec.yaml` (`0.1.0+1` foundation). Bump minor per sprint release PR to `main`, build number per APK.
- Schema version tracked in `DATABASE_DESIGN.md`; breaking schema changes require a decision entry.
- Flutter SDK pinned in `.github/workflows/ci.yml` (`FLUTTER_VERSION`) and `docs/GETTING_STARTED.md`.

## Firebase
Firebase Emulator for development and tests; shared cloud project `studyflow-miu` for integration/demo (D-012, D-013). No service-account keys or tokens in Git. Client config (`firebase_options.dart`, `google-services.json`, `firebase.json`, `.firebaserc`, rules, indexes) is committed (D-016). Startup: `lib/core/services/firebase_bootstrap.dart` initialises Firebase and, in debug/profile, points Auth and Firestore at the emulators explicitly (backend chosen by `firebase_environment.dart`); repositories get instances from `firebaseAuthProvider` / `firestoreProvider`, never `FirebaseAuth.instance` / `FirebaseFirestore.instance` directly. Setup and commands: `GETTING_STARTED.md` section 5.
