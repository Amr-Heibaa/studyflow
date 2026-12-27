# app — root widget, auth gate and tab shell (SF-007)

| File | Role |
|---|---|
| `studyflow_app.dart` | `StudyFlowApp`: `MaterialApp` with `AppTheme.light()/dark()`, `themeModeProvider` (`lib/features/settings/`, SF-023), home = `AuthGate`. `main.dart` runs `ProviderScope(child: StudyFlowApp())`. SF-002 adds Firebase init in `main.dart` only |
| `auth_gate.dart` | `authStatusProvider` (`unknown` / `signedOut` / `needsSetup` / `signedIn`) → splash (S01), auth flow (S02–S03), first-time setup (S04, SF-010) or `AppShell`. Derived from `authStateProvider` + `accountSetupProvider` (SF-009); a failed account setup shows a retry screen. Also starts the clean-up of abandoned scan images (`scanImageCleanupProvider`, SF-020) |
| `app_shell.dart` | `NavigationBar` + `IndexedStack`; tab state is preserved; Android back on a non-Home tab returns to Home |
| `double_tap_guard.dart` | `DoubleTapGuard`, around the tabs: the second tap of a double tap that switched the tab presses nothing on the new tab. Scrolls, long presses, taps elsewhere and screen-reader actions work at once (D-054) |
| `shell_destinations.dart` | `ShellTab` enum, `shellDestinationsProvider` (the 5 tab root screens), `shellTabProvider` (selected tab) |

## Tab screens and pushed screens
All five tabs show their real screen (SFP-38); no placeholder is left:

| Tab | Screen | Folder |
|---|---|---|
| Home | `DashboardScreen` (S05); the shell gives it the callbacks that switch tabs and open the scanner | `lib/features/dashboard/` |
| Courses | `CoursesScreen` (S06) | `lib/features/courses/` |
| Tasks | `TasksScreen` (S10); its `onScanTask` opens the scanner (S19, S20) | `lib/features/tasks/` |
| Calendar | `CalendarScreen` (S13) | `lib/features/calendar/` |
| Planner | `PlannerScreen` (S16) | `lib/features/planner/` |

- A tab screen has its own `Scaffold` (app bar, FAB) but no bottom bar.
- Secondary screens (details, forms) are pushed with `Navigator.of(context).push(...)`. Do not add routes or a routing package. Where each of the 26 views is reached from: `docs/UI_UX_DESIGN.md`.
- To jump to another tab (e.g. a dashboard shortcut): `ref.read(shellTabProvider.notifier).select(ShellTab.tasks)`.
- A new view, or a new way to one, also goes into `test/app/route_reachability_test.dart`, which opens all 26 from the real buttons and leaves them with Back.

## Authentication seam
- `authStatusProvider` is the **only** thing navigation reads. Since SF-009 it maps `AuthRepository.watchAuthState()` and reports `signedIn` only after the account's profile, settings and planner-state documents are confirmed. Since SF-010 a student whose profile has `onboardingCompleted == false` gets `needsSetup` (`firstTimeSetupProvider`, `lib/features/onboarding/providers/`); a missing or unreadable profile never blocks the tabs. Once that is answered for an account, reading the profile again keeps the answer (SFP-38), unless its profile never loaded: going back to the splash would close the student's screens and lose typed text.
- The SF-007 development preview switch is **removed**; sign in with a synthetic account on the Firebase Emulator instead.
- **User-scoped state (SFP-48):** UI state and controllers `ref.watch(currentUidProvider)` (`shellTabProvider` does this). Stored data from a stream or future needs more, because a rebuilt provider keeps its previous value while loading and after an error: use `watchAccountData` (`lib/core/utils/account_data.dart`, see `docs/ARCHITECTURE.md`).
- `StudyFlowApp` keys `MaterialApp` by the uid, so every account gets a new navigator: pushed screens, dialogs and typed input never outlive their session. A `GlobalKey`, overlay or static variable outside `MaterialApp` would escape this; do not keep student data there.
- **Work outside the gate waits while `accountSetupProvider(uid)` runs** (SFP-38), but not after it failed: a student without a connection still needs the reminders. A provider that `StudyFlowApp` watches runs before the gate opens. For a new account the planner state does not exist then, its read ends in a final error, and a provider that keeps it alive shows that error to every screen. `reminderPlanProvider` waits for this reason.
- Log out lives on Profile (S24) and Settings (S25). Home, Tasks, Calendar and Planner show `ProfileButton` (`lib/features/profile/presentation/widgets/profile_button.dart`, initials avatar → `ProfileScreen`). Tests that pump the whole app get an in-memory profile per account from `pumpStudyFlowApp` (`setupCompleted`, `profiles`).
- Widget tests use `FakeAuthRepository` (`test/auth/fake_auth_repository.dart`; `pumpStudyFlowApp(tester, auth: ...)`) or override the status:
  `ProviderScope(overrides: [authStatusProvider.overrideWithValue(AuthStatus.signedIn)], child: const StudyFlowApp())`.
