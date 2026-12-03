# app — root widget, auth gate and tab shell (SF-007)

| File | Role |
|---|---|
| `studyflow_app.dart` | `StudyFlowApp`: `MaterialApp` with `AppTheme.light()/dark()`, `themeModeProvider`, home = `AuthGate`. `main.dart` runs `ProviderScope(child: StudyFlowApp())`. SF-002 adds Firebase init in `main.dart` only |
| `auth_gate.dart` | `authStatusProvider` (`unknown` / `signedOut` / `signedIn`) → splash, auth flow or `AppShell`. **Placeholder auth** until SF-009 |
| `app_shell.dart` | `NavigationBar` + `IndexedStack`; tab state is preserved; Android back on a non-Home tab returns to Home |
| `shell_destinations.dart` | `ShellTab` enum, `shellDestinationsProvider` (the 5 tab root screens), `shellTabProvider` (selected tab) |
| `placeholder_tab_screen.dart` | Temporary tab screen that says which task delivers the real one |

## Plugging in your tab screen (feature owners)
In the PR that delivers your tab's root screen, change **only** your entry's `builder` in `shell_destinations.dart`:

| Tab | Task | Replace with |
|---|---|---|
| Home | SF-033 (M5) | dashboard screen |
| Courses | SF-011 (M2) | courses screen |
| Tasks | SF-013 (M2) | tasks screen |
| Calendar | SF-016 (M3) | calendar screen |
| Planner | SF-025 (M4) | planner screen |

- Your root screen has its own `Scaffold` (app bar, FAB) but no bottom bar.
- Secondary screens (details, forms) are pushed with `Navigator.of(context).push(...)`. Do not add routes or a routing package.
- To jump to another tab (e.g. a dashboard shortcut): `ref.read(shellTabProvider.notifier).select(ShellTab.tasks)`.
- Keep labels, icons and order unchanged. If two PRs touch `shell_destinations.dart`, each changes a different line; resolve conflicts by keeping both.

## Authentication seam
- `authStatusProvider` is the **only** thing navigation reads. SF-009 replaces its body with a mapping from `AuthRepository.watchAuthState()`. SF-010/SF-034 add the first-time-setup branch.
- **Development preview (temporary):** in **debug builds only**, the auth placeholder shows *Open app shell (development only)*. It sets the in-memory `devPreviewSessionProvider`; the shell then shows a *Development preview · not signed in* banner with *Exit*. Release builds have no button and no way to set it. SF-009 removes this switch.
- Tests do not use the button. They override the provider:
  `ProviderScope(overrides: [authStatusProvider.overrideWithValue(AuthStatus.signedIn)], child: const StudyFlowApp())`.
