# feature: planner

Pure Dart scheduling engine (domain/engine) + plan review/accept/move (FR-06; S15-S18).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Availability input (SF-015, SFP-19)
`presentation/planner_availability_input.dart`: `plannerAvailabilityInputProvider` gives the next planning run the stored weekly availability (`WeeklyAvailability`), the overrides inside the seven-day horizon (`Map<LocalDate, DateOverride>`, `null` = weekly applies, `[]` = unavailable) and `StudyPreferences.fromSettings(settings/main)`, unchanged. Pure mappers: `toWeeklyAvailability`, `toDateOverrides`.

`presentation/planner_class_input.dart` (SF-014): `plannerClassSlotsProvider` gives the stored weekly classes as `ClassSlot`s (ISO weekday + local minutes), leaving out classes of archived courses; it updates on every class change. Pure mapper: `toClassSlots`.

## Atomic planner access (SF-024 / SFP-28)

- `data/firebase_planner_repository.dart`: owner-scoped Firestore streams and
  revision-fenced server snapshot, proposal generation, atomic acceptance and
  `moveSession`, `unpinSession`. No planning operation writes task remaining work or study logs.
- `providers/planner_providers.dart`: `plannerRepositoryProvider`,
  `plannerStateProvider`, `studySessionsProvider` (UTC window), and transient
  `plannerProposalProvider` (`generate`, explicit `accept`, `reject`, `moveSession`, `unpinSession`).
  D-044 (SFP-48): the public plan/state/calendar providers are plain
  `Provider<AsyncValue<T>>` facades with no public `.future`. The UTC window
  and repository identify `studySessionsOf`; `plannerStateOf` is keyed by
  repository. Calendar shares the same sessions stream. Invalidate these
  families to retry, not the facades. Signed-out calendar sessions are empty;
  planner streams have an account error without old data. Operations capture
  one repository before the first await and discard late results on account
  changes. Generation uses repository snapshots, not asynchronous provider
  reads, so `readAccountData` is not applicable here.
- `generateProposal()` is a feature-local `PlannerProposalRepository` operation;
  `PlannerRepository` keeps its existing operations; SFP-50 adds `unpinSession`. Proposal slots use
  profile-local calendar fields (UTC-shaped carrier values); persisted sessions
  and `generatedAt` are actual UTC instants. The repository converts via D-037.
- A move preserves identity, duration and original session plan revision; it sets `isPinned = true` atomically (SFP-49, D-041 amendment). Valid moved sessions are kept on subsequent replans. A successful move increments `inputRevision` once; rejection is read-only.
- SFP-50 unpins only the owner's future planned session; eligible already-unpinned sessions are no-ops. The transaction clears only its pin and increments `inputRevision` once, leaving the time and workload untouched. Pending proposals become stale; adaptive replanning (SFP-30) offers a new one, and only an accepted plan may reschedule it. A later move pins it again.
- SFP-29 owns screens, widgets and presentation feedback; SFP-50 adds Unpin to S18; SFP-30 owns automatic
  replanning triggers. See D-041/D-042 for the approved boundary and TZ handling.
- D-043 (M1 confirmed): replan around ongoing accepted sessions without
  emitting or modifying them; reserve their time, break and planned workload/
  budget in the engine. Manual moves leave `generatedFromInputRevision`
  unchanged; profile time-zone changes invalidate pending proposals.
- D-045 (M1 and M4 confirmed): the configured break spans separate same-day
  availability intervals; existing gaps count. Engine placement and deadline
  protection share the reservation rule, while repository validation is unchanged.
- Snapshot mapping stays in the data layer rather than importing provider-bearing
  presentation files. `planner_snapshot_test.dart` checks parity with the
  existing SF-014/SF-015 mappers, including archived courses and null/empty
  override semantics.
- SFP-29: if acceptance loses its response after the transaction committed, a
  retry of the old proposal may be stale. Refresh the accepted-plan/state streams
  before offering a new proposal; do not assume a network error means no commit.

Regression commands: `flutter test test/planner` and, with the Auth/Firestore
emulators running and an Android emulator connected,
`flutter test integration_test/planner_repository_emulator_test.dart`.

## Planner screens (SF-025 / SFP-29)

| Piece | File | Notes |
|---|---|---|
| S16 Study planner | `presentation/screens/planner_screen.dart` | Planner tab: seven days from today in the profile time zone, day totals, "plan is out of date" notice, Generate. Without study time (`planningSetupProvider`) it links to S15 instead of generating |
| S17 Review | `presentation/screens/plan_review_screen.dart` | Shows `plannerProposalProvider`: counts, warnings, Changes / Current / Suggested with reasons. Only Accept saves; Reject and Back drop the proposal. After a failed accept it reads the plan again and generates a new proposal |
| S18 Session details | `presentation/screens/session_details_screen.dart` | `SessionDetailsScreen(session:)`, opened from S16, S13 and Home (S05). Reschedules a future session whose task is still open and in the same active course (a refused move shows the repository's reason), opens S21. Moving a pinned session opens a new proposal. Live pin status and eligible Unpin action; unpinning never changes the accepted plan |
| Comparison | `domain/plan_diff.dart` | Pure `diffPlans`: added / moved / removed / kept |
| Automatic replanning | `providers/replanning_provider.dart` | `adaptiveReplanProvider` (SF-026) fills `plannerProposalProvider` when `PlannerView.needsReplan`; S16 keeps it running and offers "Review new plan". It waits while S17 is open. `invalidSessionsProvider` flags accepted sessions that no longer fit, with the reason |
| Screen data | `providers/planner_view_provider.dart` | `plannerViewProvider` derives `PlannerView` from the account-keyed streams (D-044). What counts as missed is in `domain/missed_sessions.dart`, shared with the missed-session alerts (SF-030) |

Reasons are part of the proposal only (`StudySession` stores none), so S18 does
not show them. S18 opens the timer (S21) and the manual log (S22) for its session (SF-028).

## Jira tasks touching this folder (key — owner — title)

- SFP-9 (SF-005) — M4 Sayed Abdo — Define planner domain interfaces and test fixtures
- SFP-19 (SF-015) — M3 Abdelrahman Selim — Implement weekly availability and dated overrides
- SFP-21 (SF-017) — M4 Sayed Abdo — Implement free-time and conflict validation engine
- SFP-22 (SF-018) — M4 Sayed Abdo — Implement hybrid scoring and deadline protection
- SFP-23 (SF-019) — M4 Sayed Abdo — Implement initial pure Dart rolling study plan generator
- SFP-28 (SF-024) — M2 Abdallah ELSayed — Implement atomic planner repository and proposal revision checks
- SFP-29 (SF-025) — M4 Sayed Abdo — Implement planner screens, review and session move workflow
- SFP-30 (SF-026) — M4 Sayed Abdo — Wire adaptive replanning triggers and regression tests
- SFP-32 (SF-028) — M5 George Bassem — Integrate focus timer and manual logging with planned sessions
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes
- SFP-40 (SF-036) — M4 Sayed Abdo — Run full scheduling regression and edge-case QA

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
