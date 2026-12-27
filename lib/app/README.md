# app — root widget, auth gate and tab shell (SF-007)

| File | Role |
|---|---|
| `studyflow_app.dart` | `StudyFlowApp`: `MaterialApp` with `AppTheme.light()/dark()`, `themeModeProvider` (`lib/features/settings/`, SF-023), home = `AuthGate`. `main.dart` runs `ProviderScope(child: StudyFlowApp())`. SF-002 adds Firebase init in `main.dart` only |
| `auth_gate.dart` | `authStatusProvider` (`unknown` / `signedOut` / `needsSetup` / `signedIn`) → splash (S01), auth flow (S02–S03), first-time setup (S04, SF-010) or `AppShell`. Derived from `authStateProvider` + `accountSetupProvider` (SF-009); a failed account setup shows a retry screen. Also starts the clean-up of abandoned scan images (`scanImageCleanupProvider`, SF-020) |
| `app_shell.dart` | `NavigationBar` + `IndexedStack`; tab state is preserved; Android back on a non-Home tab returns to Home |
| `double_tap_guard.dart` | `DoubleTapGuard`, around the tabs: the second tap of a double tap that switched the tab presses nothing on the new tab. Scrolls, long presses, taps elsewhere and screen-reader actions work at once (D-054) |
| `shell_destinations.dart` | `ShellTab` enum, `shellDestinationsProvider` (the 5 tab root screens), `shellTabProvider` (selected tab) |

## Plugging in your tab screen (feature owners)
In the PR that delivers your tab's root screen, change **only** your entry's `builder` in `shell_destinations.dart`:

| Tab | Task | Replace with |
|---|---|---|
| Home | SF-033 (M1) | **done:** `DashboardScreen` (S05, `lib/features/dashboard/`); the shell gives it the callbacks that switch tabs and open the scanner |
| Courses | SF-011 (M2) | courses screen |
| Tasks | SF-013 (M2) | **done:** `TasksScreen` (S10); its `onScanTask` opens S19 (`AcademicScannerScreen`, SF-020) |
| Calendar | SF-016 (M3) | **done:** `CalendarScreen` (S13, `lib/features/calendar/presentation/screens/calendar_screen.dart`) |
| Planner | SF-025 (M4) | **done:** `PlannerScreen` (S16, `lib/features/planner/presentation/screens/planner_screen.dart`) |

- Your root screen has its own `Scaffold` (app bar, FAB) but no bottom bar.
- Secondary screens (details, forms) are pushed with `Navigator.of(context).push(...)`. Do not add routes or a routing package.
- To jump to another tab (e.g. a dashboard shortcut): `ref.read(shellTabProvider.notifier).select(ShellTab.tasks)`.
- Keep labels, icons and order unchanged. If two PRs touch `shell_destinations.dart`, each changes a different line; resolve conflicts by keeping both.

## Authentication seam
- `authStatusProvider` is the **only** thing navigation reads. Since SF-009 it maps `AuthRepository.watchAuthState()` and reports `signedIn` only after the account's profile, settings and planner-state documents are confirmed. Since SF-010 a student whose profile has `onboardingCompleted == false` gets `needsSetup` (`firstTimeSetupProvider`, `lib/features/onboarding/providers/`); a missing or unreadable profile never blocks the tabs.
- The SF-007 development preview switch is **removed**; sign in with a synthetic account on the Firebase Emulator instead.
- **User-scoped state (SFP-48):** UI state and controllers `ref.watch(currentUidProvider)` (`shellTabProvider` does this). Stored data from a stream or future needs more, because a rebuilt provider keeps its previous value while loading and after an error: use `watchAccountData` (`lib/core/utils/account_data.dart`, see `docs/ARCHITECTURE.md`).
- `StudyFlowApp` keys `MaterialApp` by the uid, so every account gets a new navigator: pushed screens, dialogs and typed input never outlive their session. A `GlobalKey`, overlay or static variable outside `MaterialApp` would escape this; do not keep student data there.
- Log out lives on Profile (S24) and Settings (S25). Home, Tasks, Calendar and Planner show `ProfileButton` (`lib/features/profile/presentation/widgets/profile_button.dart`, initials avatar → `ProfileScreen`). Tests that pump the whole app get an in-memory profile per account from `pumpStudyFlowApp` (`setupCompleted`, `profiles`).
- Widget tests use `FakeAuthRepository` (`test/auth/fake_auth_repository.dart`; `pumpStudyFlowApp(tester, auth: ...)`) or override the status:
  `ProviderScope(overrides: [authStatusProvider.overrideWithValue(AuthStatus.signedIn)], child: const StudyFlowApp())`.
