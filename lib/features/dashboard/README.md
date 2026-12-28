# feature: dashboard

Home (FR-02, US-30; S05), delivered by SFP-37 (SF-033). Decision: D-054.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

Home only reads. It has no repository, no stored value and no formula of its own; every change is made on the screen a tap opens.

| Section | Source | Opens |
|---|---|---|
| Date and greeting | `dashboardHeaderProvider` | Statistics (S23), Profile (S24) |
| Set up StudyFlow, until all four steps are done | `dashboardSetupProvider` | course, class, availability and task forms |
| "Your study plan needs an update" | `PlannerView.needsReplan` (D-043, D-051) | Planner tab |
| Today | `studyStatisticsProvider`, `StatisticsPeriod.today` | |
| Add task, Scan task, Plan | | S12, S19, Planner tab |
| Next session | `dashboardPlanProvider` | S18, which owns the timer and logging |
| Overdue, Upcoming deadlines (4 rows each) | `dashboardDeadlinesProvider` | S11, Tasks tab |
| Today's classes | `dashboardClassesProvider` | Calendar tab, on today |
| Last 7 days | `studyStatisticsProvider`, `StatisticsPeriod.last7Days` | S23 |

- **Pure rules** are in `domain/dashboard.dart`: what is overdue or upcoming, today's classes, the next session, and when time alone changes something.
- **Archived courses** are left out of the lists; the statistics still count them. The overdue list can therefore be shorter than the overdue rate on S23.
- **Time:** `dashboardNowProvider` sets one timer to the next instant that matters for the lists; the statistics and the planner view have their own. There is no ticking clock, so nothing on Home shows a countdown. `refreshDashboardTime` runs when the app resumes.
- **Sections are independent:** each one loads, fails and retries alone. They use one-line messages, because the shared full-screen views do not fit in a list.
- **Not a lazy list:** a section scrolled out of a `ListView` would drop its auto-disposed reads.
- **Accounts (D-044):** every provider that exposes student data combines account-keyed facades and is in `test/account_isolation/`.
- **Navigation:** features never import `lib/app`, so `shell_destinations.dart` passes the callbacks that switch tabs and open the scanner.

Tests: `test/dashboard/`, `test/account_isolation/`, `integration_test/dashboard_emulator_test.dart`.

## Jira tasks touching this folder (key — owner — title)

- SFP-37 (SF-033) — M1 Amr Heiba — Implement reactive student dashboard and navigation shortcuts
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
