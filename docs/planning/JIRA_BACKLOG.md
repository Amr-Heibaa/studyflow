# StudyFlow — Jira Backlog V1.0

Planning estimates, not actual Jira objects. Stable SF IDs must be mapped to Jira keys. Owner roles are placeholders.

41 tasks; 4 sprints; 130 directed blocking dependencies; all 34 User Stories covered.

## StudyFlow Sprint 0 - Foundation
2026-11-30 to 2026-12-02 inclusive (Africa/Cairo). Runnable Android scaffold, shared contracts, safe Firebase/emulator and integration seams

| ID | Task | Owner | Waits for | SP |
|---|---|---|---|---:|
| SF-001 | Initialize repository and verified Flutter Android scaffold | M1 | None | 5 |
| SF-002 | Configure Firebase and owner-scoped data foundation | M1 | SF-001 | 5 |
| SF-003 | Define shared student, course and task models/contracts | M2 | SF-001 | 3 |
| SF-004 | Define calendar, availability and settings contracts | M3 | SF-001 | 3 |
| SF-005 | Define planner domain interfaces and test fixtures | M4 | SF-001 | 3 |
| SF-006 | Verify Android OCR and define study log contract | M5 | SF-001 | 3 |
| SF-007 | Implement shared app shell, theme and auth navigation seam | M1 | SF-001 | 5 |
| SF-008 | Review shared contracts and publish foundation baseline | M1 | SF-002, SF-003, SF-004, SF-005, SF-006, SF-007 | 3 |

### SF-001 — Initialize repository and verified Flutter Android scaffold
Stable ID: SF-001 | Owner: M1 (Team Lead / Core & Auth) | Sprint: S0
User stories: Foundation / QA / Delivery

Objective: Initialize repository and verified Flutter Android scaffold

Implementation tasks:
- [ ] Confirm GitHub owner and private repo, toolchain and Android application ID
- [ ] Initialize Flutter app and main/develop workflow
- [ ] Record tested setup commands, SDK and dependencies
- [ ] Configure CI format/analyze/test and repository access

Acceptance criteria:
- [ ] Clean clone runs documented bootstrap
- [ ] Flutter scaffold builds or exact local tooling blocker recorded
- [ ] CI checks are configured and actual results reported
- [ ] No secret or live credential committed

WAITS FOR (hard blockers; map to actual Jira keys):
- None

Expected code/doc areas:
- README.md
- pubspec.yaml
- .github/workflows/ci.yml
- docs/GETTING_STARTED.md

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-002 — Configure Firebase and owner-scoped data foundation
Stable ID: SF-002 | Owner: M1 (Team Lead / Core & Auth) | Sprint: S0
User stories: Foundation / QA / Delivery

Objective: Configure Firebase and owner-scoped data foundation

Implementation tasks:
- [ ] Confirm Firebase project or use emulators
- [ ] Wire Auth/Firestore initialization and dev emulator config
- [ ] Define deny-by-default owner scoped rules and indexes
- [ ] Document safe local setup

Acceptance criteria:
- [ ] Unauthenticated and cross-user read/write denied in emulator
- [ ] App connects to authorized environment or emulator
- [ ] No test-mode production rules
- [ ] Config requirements documented

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-001: Initialize repository and verified Flutter Android scaffold

Expected code/doc areas:
- lib/main.dart
- lib/core/services/
- firestore.rules
- firestore.indexes.json
- firebase.json

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-003 — Define shared student, course and task models/contracts
Stable ID: SF-003 | Owner: M2 (Academic Management & Analytics) | Sprint: S0
User stories: Foundation / QA / Delivery

Objective: Define shared student, course and task models/contracts

Implementation tasks:
- [ ] Implement pure domain models, enum values and date conversion contract
- [ ] Define course/task repositories and fixtures
- [ ] Review field names with planner/scanner owners
- [ ] Write model serialization/validation tests

Acceptance criteria:
- [ ] Models match database spec
- [ ] Required/optional fields and enum validation tested
- [ ] No Firebase SDK in shared domain models
- [ ] Mock repositories available

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-001: Initialize repository and verified Flutter Android scaffold

Expected code/doc areas:
- lib/models/
- lib/features/courses/data/
- lib/features/tasks/data/
- test/models/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-004 — Define calendar, availability and settings contracts
Stable ID: SF-004 | Owner: M3 (Calendar, Availability & Notifications) | Sprint: S0
User stories: Foundation / QA / Delivery

Objective: Define calendar, availability and settings contracts

Implementation tasks:
- [ ] Implement class/time slot/override/settings models
- [ ] Establish weekday/minute and local-date semantics
- [ ] Provide test fixtures and repository interfaces
- [ ] Agree timezone and day-boundary handling

Acceptance criteria:
- [ ] ISO weekday and time ranges validated
- [ ] Weekly and override examples round-trip
- [ ] Mock availability/calendar interfaces usable by planner
- [ ] No duplicate settings model

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-001: Initialize repository and verified Flutter Android scaffold

Expected code/doc areas:
- lib/models/
- lib/features/calendar/
- lib/features/settings/
- test/models/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-005 — Define planner domain interfaces and test fixtures
Stable ID: SF-005 | Owner: M4 (Smart Planner & Engine) | Sprint: S0
User stories: Foundation / QA / Delivery

Objective: Define planner domain interfaces and test fixtures

Implementation tasks:
- [ ] Create PlannerInput/PlanResult/TimeSlot/Warning contracts and planner state/session models
- [ ] Inject clock and define planner repository contract
- [ ] Create deterministic test fixtures, TC-01–18 skeleton with no fake passes

Acceptance criteria:
- [ ] Pure Dart boundary has no Firebase/Widgets import
- [ ] Fixtures cover pinned, deadline and shortage
- [ ] Unimplemented tests clearly marked, not claimed passing
- [ ] M2/M3 contracts reviewed

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-001: Initialize repository and verified Flutter Android scaffold

Expected code/doc areas:
- lib/features/planner/domain/
- lib/models/
- test/planner/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-006 — Verify Android OCR and define study log contract
Stable ID: SF-006 | Owner: M5 (OCR & Study Tracking) | Sprint: S0
User stories: Foundation / QA / Delivery

Objective: Verify Android OCR and define study log contract

Implementation tasks:
- [ ] Run minimal ML Kit Latin recognition spike on Android where available
- [ ] Verify image picker permissions and temporary file lifecycle
- [ ] Define StudyLog model and tracking repository interface
- [ ] Provide sample English announcements and OCR parsing fixtures

Acceptance criteria:
- [ ] Actual OCR smoke result or explicit device blocker recorded
- [ ] No image cloud upload
- [ ] Stable log identity contract documented
- [ ] Parser fixtures cover absent/ambiguous deadlines

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-001: Initialize repository and verified Flutter Android scaffold

Expected code/doc areas:
- lib/features/scanner/
- lib/features/study_tracking/
- lib/models/
- test/scanner/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-007 — Implement shared app shell, theme and auth navigation seam
Stable ID: SF-007 | Owner: M1 (Team Lead / Core & Auth) | Sprint: S0
User stories: Foundation / QA / Delivery

Objective: Implement shared app shell, theme and auth navigation seam

Implementation tasks:
- [ ] Create Material 3 light/dark/system theme and shared components
- [ ] Build navigation with five tabs and AuthGate placeholder
- [ ] Provide loading/empty/error and confirmation components
- [ ] Add placeholder routes for feature owners

Acceptance criteria:
- [ ] Home/Courses/Tasks/Calendar/Planner destinations work
- [ ] Themes and shared tokens match V1.2
- [ ] Widgets use placeholders without claiming features implemented
- [ ] Theme/widget tests pass

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-001: Initialize repository and verified Flutter Android scaffold

Expected code/doc areas:
- lib/app/
- lib/core/theme/
- lib/core/widgets/
- test/widgets/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-008 — Review shared contracts and publish foundation baseline
Stable ID: SF-008 | Owner: M1 (Team Lead / Core & Auth) | Sprint: S0
User stories: Foundation / QA / Delivery

Objective: Review shared contracts and publish foundation baseline

Implementation tasks:
- [ ] Reconcile shared models and repository interfaces without duplicate definitions
- [ ] Add AI instructions/docs and clean-clone setup
- [ ] Review code/CI with all owners
- [ ] Merge foundation into develop after review

Acceptance criteria:
- [ ] Five owners can identify entry points and data contracts
- [ ] Dependency and branch workflow documented
- [ ] No unresolved shared model conflicts
- [ ] Verified or explicitly blocked foundation gate

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-002: Configure Firebase and owner-scoped data foundation
- SF-003: Define shared student, course and task models/contracts
- SF-004: Define calendar, availability and settings contracts
- SF-005: Define planner domain interfaces and test fixtures
- SF-006: Verify Android OCR and define study log contract
- SF-007: Implement shared app shell, theme and auth navigation seam

Expected code/doc areas:
- AGENTS.md
- CLAUDE.md
- docs/
- lib/models/
- .github/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.

## StudyFlow Sprint 1 - Core Features
2026-12-03 to 2026-12-09 inclusive (Africa/Cairo). Academic organizer, time management, engine baseline and OCR review

| ID | Task | Owner | Waits for | SP |
|---|---|---|---|---:|
| SF-009 | Implement email registration, login and logout | M1 | SF-002, SF-007, SF-008 | 5 |
| SF-010 | Implement profile and first-time setup flow | M1 | SF-009, SF-003, SF-004 | 3 |
| SF-011 | Implement course repository and management screens | M2 | SF-008, SF-003, SF-002 | 5 |
| SF-012 | Implement academic task repository and transactional CRUD | M2 | SF-008, SF-003, SF-002, SF-011 | 5 |
| SF-013 | Implement task list, details, forms, search and filters | M2 | SF-012, SF-007 | 5 |
| SF-014 | Implement recurring timetable repository and class forms | M3 | SF-008, SF-004, SF-011, SF-002 | 5 |
| SF-015 | Implement weekly availability and dated overrides | M3 | SF-008, SF-004, SF-002 | 5 |
| SF-016 | Implement daily detail and weekly academic calendar | M3 | SF-013, SF-014, SF-015, SF-007 | 3 |
| SF-017 | Implement free-time and conflict validation engine | M4 | SF-008, SF-004, SF-005 | 5 |
| SF-018 | Implement hybrid scoring and deadline protection | M4 | SF-017, SF-003, SF-005 | 5 |
| SF-019 | Implement initial pure Dart rolling study plan generator | M4 | SF-017, SF-018, SF-005 | 5 |
| SF-020 | Implement English image capture and on-device OCR | M5 | SF-006, SF-007, SF-008 | 5 |
| SF-021 | Implement Dart single-task parsing and editable review | M5 | SF-020, SF-012, SF-003 | 5 |
| SF-022 | Implement timer controller and manual study log input seam | M5 | SF-008, SF-006, SF-007 | 3 |
| SF-023 | Build settings and theme controls | M1 | SF-007, SF-008, SF-015, SF-009 | 3 |

### SF-009 — Implement email registration, login and logout
Stable ID: SF-009 | Owner: M1 (Team Lead / Core & Auth) | Sprint: S1
User stories: US-01, US-02

Objective: Implement email registration, login and logout

Implementation tasks:
- [ ] Integrate Firebase Auth email/password and Riverpod auth stream
- [ ] Validate email/password and surface safe errors
- [ ] Create profile/default settings/planner state for new user idempotently
- [ ] Route login/register/logout via AuthGate and dispose user state

Acceptance criteria:
- [ ] New account starts empty
- [ ] Valid login/logout and invalid credential errors handled
- [ ] Switching users does not leak state
- [ ] Emulator auth tests and UI validation tests pass

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-002: Configure Firebase and owner-scoped data foundation
- SF-007: Implement shared app shell, theme and auth navigation seam
- SF-008: Review shared contracts and publish foundation baseline

Expected code/doc areas:
- lib/features/auth/
- lib/app/auth_gate.dart
- test/auth/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-010 — Implement profile and first-time setup flow
Stable ID: SF-010 | Owner: M1 (Team Lead / Core & Auth) | Sprint: S1
User stories: US-03

Objective: Implement profile and first-time setup flow

Implementation tasks:
- [ ] Implement profile edit and optional university
- [ ] Implement skippable onboarding steps for course/availability/preferences using shared interfaces
- [ ] Persist completion and allow later setup
- [ ] Do not seed demo data

Acceptance criteria:
- [ ] Profile is editable and owner scoped
- [ ] Skip routes to main shell
- [ ] Incomplete setup blocks only plan generation when needed
- [ ] Returning student is not forced through completed onboarding

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-009: Implement email registration, login and logout
- SF-003: Define shared student, course and task models/contracts
- SF-004: Define calendar, availability and settings contracts

Expected code/doc areas:
- lib/features/profile/
- lib/features/onboarding/
- lib/features/auth/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-011 — Implement course repository and management screens
Stable ID: SF-011 | Owner: M2 (Academic Management & Analytics) | Sprint: S1
User stories: US-04, US-06

Objective: Implement course repository and management screens

Implementation tasks:
- [ ] Implement owner-scoped course stream and add/edit/archive/restore
- [ ] Validate course fields and enum values
- [ ] Use shared form/card widgets
- [ ] Update revision on course changes affecting planner

Acceptance criteria:
- [ ] Course CRUD/archive/restore works without losing history
- [ ] Archived courses excluded from active lists
- [ ] Invalid input rejected
- [ ] Repository and widget tests cover owner and archive behavior

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-008: Review shared contracts and publish foundation baseline
- SF-003: Define shared student, course and task models/contracts
- SF-002: Configure Firebase and owner-scoped data foundation

Expected code/doc areas:
- lib/features/courses/
- test/courses/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-012 — Implement academic task repository and transactional CRUD
Stable ID: SF-012 | Owner: M2 (Academic Management & Analytics) | Sprint: S1
User stories: US-07, US-08, US-09

Objective: Implement academic task repository and transactional CRUD

Implementation tasks:
- [ ] Implement create/edit/soft-delete/complete task and reactive streams
- [ ] Validate active course, positive duration, timestamps and enums
- [ ] Derive overdue using current time
- [ ] Increment inputRevision atomically on planning changes

Acceptance criteria:
- [ ] Valid task saved to owner path
- [ ] Overdue uses exact deadline timestamp
- [ ] Soft deletion preserves study history
- [ ] Completion separate from session status
- [ ] Invalid task rejected
- [ ] Repository tests pass

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-008: Review shared contracts and publish foundation baseline
- SF-003: Define shared student, course and task models/contracts
- SF-002: Configure Firebase and owner-scoped data foundation
- SF-011: Implement course repository and management screens

Expected code/doc areas:
- lib/features/tasks/data/
- lib/features/tasks/domain/
- firestore.rules
- test/tasks/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-013 — Implement task list, details, forms, search and filters
Stable ID: SF-013 | Owner: M2 (Academic Management & Analytics) | Sprint: S1
User stories: US-07, US-08, US-09, US-10

Objective: Implement task list, details, forms, search and filters

Implementation tasks:
- [ ] Build S10–S12 using shared repository/controller
- [ ] Support types, priorities, dates, estimated duration and editable status
- [ ] Search/filter active tasks by text/course/type/status/priority
- [ ] Wire scanner entry and completion confirmation

Acceptance criteria:
- [ ] Task changes reactively shown
- [ ] Forms handle required values and errors
- [ ] Combined filters and search correct
- [ ] Delete/complete confirmed
- [ ] Dark mode and empty state tested

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-012: Implement academic task repository and transactional CRUD
- SF-007: Implement shared app shell, theme and auth navigation seam

Expected code/doc areas:
- lib/features/tasks/presentation/
- lib/features/tasks/providers/
- test/tasks/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-014 — Implement recurring timetable repository and class forms
Stable ID: SF-014 | Owner: M3 (Calendar, Availability & Notifications) | Sprint: S1
User stories: US-11

Objective: Implement recurring timetable repository and class forms

Implementation tasks:
- [ ] Create/add/edit/delete recurring lecture/tutorial/lab
- [ ] Validate ISO weekday, start/end minute and conflicts
- [ ] Update planner input revision
- [ ] Render S14 form with optional location

Acceptance criteria:
- [ ] Class CRUD works
- [ ] Invalid or overlapping academic class rejected
- [ ] Recurring instances respect local weekday
- [ ] Change visible to calendar and planner input

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-008: Review shared contracts and publish foundation baseline
- SF-004: Define calendar, availability and settings contracts
- SF-011: Implement course repository and management screens
- SF-002: Configure Firebase and owner-scoped data foundation

Expected code/doc areas:
- lib/features/calendar/data/
- lib/features/calendar/presentation/screens/
- test/calendar/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-015 — Implement weekly availability and dated overrides
Stable ID: SF-015 | Owner: M3 (Calendar, Availability & Notifications) | Sprint: S1
User stories: US-13, US-14

Objective: Implement weekly availability and dated overrides

Implementation tasks:
- [ ] Implement multi-slot weekly editor, date-specific replacement and blocked slots
- [ ] Normalize/validate intervals
- [ ] Persist settings for session/break and daily limit via shared repository
- [ ] Bump inputRevision atomically

Acceptance criteria:
- [ ] Weekly and override data round-trip
- [ ] Explicit empty override means unavailable that day
- [ ] Overlaps merged or clearly validated
- [ ] Day budget and preference bounds tested
- [ ] Planner receives same data

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-008: Review shared contracts and publish foundation baseline
- SF-004: Define calendar, availability and settings contracts
- SF-002: Configure Firebase and owner-scoped data foundation

Expected code/doc areas:
- lib/features/calendar/
- lib/features/settings/data/
- lib/features/planner/presentation/
- test/calendar/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-016 — Implement daily detail and weekly academic calendar
Stable ID: SF-016 | Owner: M3 (Calendar, Availability & Notifications) | Sprint: S1
User stories: US-12

Objective: Implement daily detail and weekly academic calendar

Implementation tasks:
- [ ] Render S13 with daily/weekly views
- [ ] Expand class recurrence and show task deadlines, blocked periods and planner session input seam
- [ ] Provide event details/navigation and empty states

Acceptance criteria:
- [ ] Calendar displays correct day/week and time-zone placement
- [ ] Task/course changes update reactively
- [ ] No duplicate event data
- [ ] Planner sessions can be supplied through mock provider until integration

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-013: Implement task list, details, forms, search and filters
- SF-014: Implement recurring timetable repository and class forms
- SF-015: Implement weekly availability and dated overrides
- SF-007: Implement shared app shell, theme and auth navigation seam

Expected code/doc areas:
- lib/features/calendar/presentation/
- lib/features/calendar/providers/
- test/calendar/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-017 — Implement free-time and conflict validation engine
Stable ID: SF-017 | Owner: M4 (Smart Planner & Engine) | Sprint: S1
User stories: US-15, US-19

Objective: Implement free-time and conflict validation engine

Implementation tasks:
- [ ] Generate seven local calendar days
- [ ] Merge availability and overrides, subtract classes/busy/past time and day budget
- [ ] Validate breaks, overlap, deadline and manual session move
- [ ] Use explicit injected clock

Acceptance criteria:
- [ ] TC-02/04/06/09/18 and overlap/day-boundary cases pass
- [ ] Pure Dart, no side effects
- [ ] Slots sorted and non-overlapping
- [ ] Invalid manual moves return actionable reasons

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-008: Review shared contracts and publish foundation baseline
- SF-004: Define calendar, availability and settings contracts
- SF-005: Define planner domain interfaces and test fixtures

Expected code/doc areas:
- lib/features/planner/domain/engine/time_slot_generator.dart
- lib/features/planner/domain/engine/conflict_validator.dart
- test/planner/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-018 — Implement hybrid scoring and deadline protection
Stable ID: SF-018 | Owner: M4 (Smart Planner & Engine) | Sprint: S1
User stories: US-16, US-17

Objective: Implement hybrid scoring and deadline protection

Implementation tasks:
- [ ] Calculate urgency, user priority, course difficulty and workload pressure
- [ ] Implement deadline-feasibility lookahead and deterministic ties
- [ ] Protect partial time for urgent tasks
- [ ] Generate explanations

Acceptance criteria:
- [ ] Score bounds and thresholds tested
- [ ] Urgent 90-minute quiz beats later project when capacity is last opportunity
- [ ] Partial feasible time used
- [ ] Future horizon distinguished from actual missed deadline

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-017: Implement free-time and conflict validation engine
- SF-003: Define shared student, course and task models/contracts
- SF-005: Define planner domain interfaces and test fixtures

Expected code/doc areas:
- lib/features/planner/domain/engine/priority_calculator.dart
- lib/features/planner/domain/engine/deadline_protector.dart
- test/planner/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-019 — Implement initial pure Dart rolling study plan generator
Stable ID: SF-019 | Owner: M4 (Smart Planner & Engine) | Sprint: S1
User stories: US-15, US-17

Objective: Implement initial pure Dart rolling study plan generator

Implementation tasks:
- [ ] Allocate session durations within constraints, daily budget and breaks
- [ ] Handle short final sessions, pinned valid/invalid reservations, no-time and insufficient-capacity warnings
- [ ] Return proposed sessions/explanations without writes

Acceptance criteria:
- [ ] TC-01/03/05/10/11/14/15/17 pass
- [ ] No session after deadline or over remaining work
- [ ] Completed history not modified
- [ ] Engine deterministic with fixed clock
- [ ] No writes to Firestore

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-017: Implement free-time and conflict validation engine
- SF-018: Implement hybrid scoring and deadline protection
- SF-005: Define planner domain interfaces and test fixtures

Expected code/doc areas:
- lib/features/planner/domain/engine/scheduling_engine.dart
- test/planner/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-020 — Implement English image capture and on-device OCR
Stable ID: SF-020 | Owner: M5 (OCR & Study Tracking) | Sprint: S1
User stories: US-20, US-21, US-23

Objective: Implement English image capture and on-device OCR

Implementation tasks:
- [ ] Build S19 camera/gallery flow, image preview, permission and error states
- [ ] Use ML Kit Latin text recognizer
- [ ] Dispose recognizer and temp images created by app
- [ ] Support unreadable image recovery

Acceptance criteria:
- [ ] Camera/gallery success and cancel handled
- [ ] Actual English OCR on supported Android
- [ ] No raw image stored or uploaded
- [ ] Original gallery image untouched
- [ ] Error states tested

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-006: Verify Android OCR and define study log contract
- SF-007: Implement shared app shell, theme and auth navigation seam
- SF-008: Review shared contracts and publish foundation baseline

Expected code/doc areas:
- lib/features/scanner/data/
- lib/features/scanner/presentation/
- test/scanner/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-021 — Implement Dart single-task parsing and editable review
Stable ID: SF-021 | Owner: M5 (OCR & Study Tracking) | Sprint: S1
User stories: US-21, US-22, US-23

Objective: Implement Dart single-task parsing and editable review

Implementation tasks:
- [ ] Parse title/course/type/deadline/description when explicit
- [ ] Flag ambiguous or missing fields
- [ ] Build S20 review with required student duration and priority
- [ ] Confirm save through shared TaskRepository and source=ocr

Acceptance criteria:
- [ ] Single task only
- [ ] No invented deadline/course
- [ ] Review edits saved exactly once on confirmation
- [ ] Cancel saves nothing
- [ ] Task appears in Tasks/Calendar input
- [ ] Parser fixtures pass

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-020: Implement English image capture and on-device OCR
- SF-012: Implement academic task repository and transactional CRUD
- SF-003: Define shared student, course and task models/contracts

Expected code/doc areas:
- lib/features/scanner/domain/
- lib/features/scanner/providers/
- lib/features/scanner/presentation/
- test/scanner/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-022 — Implement timer controller and manual study log input seam
Stable ID: SF-022 | Owner: M5 (OCR & Study Tracking) | Sprint: S1
User stories: US-24, US-25

Objective: Implement timer controller and manual study log input seam

Implementation tasks:
- [ ] Implement injected-clock timer start/pause/resume/finish and lifecycle handling
- [ ] Build S21/S22 with task/course selection and validation
- [ ] Use mock log repository initially
- [ ] Ensure duplicate finish cannot create repeated save request

Acceptance criteria:
- [ ] Timer reflects elapsed time across lifecycle changes
- [ ] Manual duration >0
- [ ] Cancel does not record
- [ ] Explicit finish produces one log command
- [ ] Unit/widget tests pass

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-008: Review shared contracts and publish foundation baseline
- SF-006: Verify Android OCR and define study log contract
- SF-007: Implement shared app shell, theme and auth navigation seam

Expected code/doc areas:
- lib/features/study_tracking/providers/
- lib/features/study_tracking/presentation/
- test/study_tracking/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-023 — Build settings and theme controls
Stable ID: SF-023 | Owner: M1 (Team Lead / Core & Auth) | Sprint: S1
User stories: US-33, US-34

Objective: Build settings and theme controls

Implementation tasks:
- [ ] Build S25 settings, theme mode persistence and navigation to availability/notifications
- [ ] Coordinate shared preferences with M3
- [ ] Add loading/error state and sign-out access

Acceptance criteria:
- [ ] Light/dark/system toggle persists
- [ ] Settings use shared model and owner state
- [ ] Planning-affecting edits update revision through correct repository
- [ ] No duplicate settings document

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-007: Implement shared app shell, theme and auth navigation seam
- SF-008: Review shared contracts and publish foundation baseline
- SF-015: Implement weekly availability and dated overrides
- SF-009: Implement email registration, login and logout

Expected code/doc areas:
- lib/features/settings/
- lib/core/theme/
- test/settings/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.

## StudyFlow Sprint 2 - Integration & Smart Features
2026-12-10 to 2026-12-15 inclusive (Africa/Cairo). Complete smart plan, tracking, analytics, reminders and integrated flows

| ID | Task | Owner | Waits for | SP |
|---|---|---|---|---:|
| SF-024 | Implement atomic planner repository and proposal revision checks | M4 | SF-019, SF-012, SF-014, SF-015, SF-002 | 5 |
| SF-025 | Implement planner screens, review and session move workflow | M4 | SF-024, SF-019, SF-016, SF-007 | 5 |
| SF-026 | Wire adaptive replanning triggers and regression tests | M4 | SF-025, SF-012, SF-014, SF-015, SF-021, SF-027 | 5 |
| SF-027 | Implement idempotent study log and remaining workload transaction | M5 | SF-012, SF-022, SF-002 | 5 |
| SF-028 | Integrate focus timer and manual logging with planned sessions | M5 | SF-027, SF-025, SF-022 | 3 |
| SF-029 | Implement reminder preferences and Android notifications | M3 | SF-014, SF-015, SF-016, SF-023, SF-024 | 5 |
| SF-030 | Integrate missed-session and overdue notifications | M3 | SF-029, SF-026 | 3 |
| SF-031 | Implement course details and progress aggregation | M2 | SF-011, SF-012, SF-014, SF-027 | 3 |
| SF-032 | Implement study statistics screen and derived analytics | M2 | SF-027, SF-024, SF-031 | 5 |
| SF-033 | Implement reactive student dashboard and navigation shortcuts | M1 | SF-013, SF-016, SF-025, SF-031, SF-032, SF-009 | 5 |
| SF-034 | Integrate authentication, onboarding and all module routes | M1 | SF-010, SF-013, SF-016, SF-021, SF-025, SF-028, SF-029, SF-032, SF-033 | 5 |
| SF-035 | Harden task/course lifecycle and Firestore validation rules | M2 | SF-012, SF-024, SF-027, SF-031 | 3 |

### SF-024 — Implement atomic planner repository and proposal revision checks
Stable ID: SF-024 | Owner: M4 (Smart Planner & Engine) | Sprint: S2
User stories: US-18

Objective: Implement atomic planner repository and proposal revision checks

Implementation tasks:
- [ ] Wire plan streams and planner state
- [ ] Compare expected inputRevision and planRevision inside transaction
- [ ] Revalidate current time and constraints before accept
- [ ] Replace future planned sessions only, preserve completed/history
- [ ] Reject stale proposal and surface errors

Acceptance criteria:
- [ ] TC-12/16 pass including stale revision
- [ ] Reject leaves accepted plan unchanged
- [ ] Accepted plan stored atomically
- [ ] No persistent remaining-work decrement from planning
- [ ] Emulator repository tests pass

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-019: Implement initial pure Dart rolling study plan generator
- SF-012: Implement academic task repository and transactional CRUD
- SF-014: Implement recurring timetable repository and class forms
- SF-015: Implement weekly availability and dated overrides
- SF-002: Configure Firebase and owner-scoped data foundation

Expected code/doc areas:
- lib/features/planner/data/
- lib/features/planner/providers/
- test/planner/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-025 — Implement planner screens, review and session move workflow
Stable ID: SF-025 | Owner: M4 (Smart Planner & Engine) | Sprint: S2
User stories: US-15, US-17, US-18, US-19

Objective: Implement planner screens, review and session move workflow

Implementation tasks:
- [ ] Build S16–S18 plan/day list, warnings, reasons and comparison
- [ ] Allow manual move with conflict validation
- [ ] Revalidate pinned sessions
- [ ] Accept/reject explicit
- [ ] Link session to timer seam

Acceptance criteria:
- [ ] Seven-day plan displayed
- [ ] Invalid move rejected with reason
- [ ] Pinned change produces proposal
- [ ] Accept/reject correct
- [ ] Empty/infeasible setup handled
- [ ] UI matches prototype

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-024: Implement atomic planner repository and proposal revision checks
- SF-019: Implement initial pure Dart rolling study plan generator
- SF-016: Implement daily detail and weekly academic calendar
- SF-007: Implement shared app shell, theme and auth navigation seam

Expected code/doc areas:
- lib/features/planner/presentation/
- lib/features/planner/providers/
- test/planner/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-026 — Wire adaptive replanning triggers and regression tests
Stable ID: SF-026 | Owner: M4 (Smart Planner & Engine) | Sprint: S2
User stories: US-18, US-19

Objective: Wire adaptive replanning triggers and regression tests

Implementation tasks:
- [ ] Observe planning revisions for task/course/class/availability/preferences/session/log changes
- [ ] Detect missed sessions
- [ ] Generate fresh proposals without silent replacement
- [ ] Flag invalid accepted sessions if declined
- [ ] Cover all engine tests and edge cases

Acceptance criteria:
- [ ] TC-07/08/11/12/13/16/18 pass
- [ ] OCR new task and timer log trigger proposals
- [ ] Stale proposal cannot overwrite accepted plan
- [ ] No endless stream replan loop
- [ ] History retained

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-025: Implement planner screens, review and session move workflow
- SF-012: Implement academic task repository and transactional CRUD
- SF-014: Implement recurring timetable repository and class forms
- SF-015: Implement weekly availability and dated overrides
- SF-021: Implement Dart single-task parsing and editable review
- SF-027: Implement idempotent study log and remaining workload transaction

Expected code/doc areas:
- lib/features/planner/providers/
- lib/features/planner/domain/
- test/planner/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-027 — Implement idempotent study log and remaining workload transaction
Stable ID: SF-027 | Owner: M5 (OCR & Study Tracking) | Sprint: S2
User stories: US-25, US-26

Objective: Implement idempotent study log and remaining workload transaction

Implementation tasks:
- [ ] Implement actual log repository scoped by UID
- [ ] Use stable session/log idempotency key
- [ ] Record actual minutes, update remainingMinutes and session state where applicable, increment revision atomically
- [ ] Support standalone logs and zero remaining warning

Acceptance criteria:
- [ ] Repeated save creates one log and one decrement
- [ ] Manual log valid
- [ ] Session completion never auto-completes task
- [ ] Remaining never negative
- [ ] Failed transaction surfaced
- [ ] Emulator and unit tests pass

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-012: Implement academic task repository and transactional CRUD
- SF-022: Implement timer controller and manual study log input seam
- SF-002: Configure Firebase and owner-scoped data foundation

Expected code/doc areas:
- lib/features/study_tracking/data/
- lib/features/study_tracking/providers/
- test/study_tracking/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-028 — Integrate focus timer and manual logging with planned sessions
Stable ID: SF-028 | Owner: M5 (OCR & Study Tracking) | Sprint: S2
User stories: US-24, US-25, US-26

Objective: Integrate focus timer and manual logging with planned sessions

Implementation tasks:
- [ ] Wire timer and log forms to real repository
- [ ] Support planned and standalone sessions, finish confirmation and error retry
- [ ] Show exhausted-estimate action
- [ ] Trigger plan proposal via revision and notify analytics stream

Acceptance criteria:
- [ ] Timer or manual session recorded once
- [ ] Actual duration persisted
- [ ] Remaining minutes change correctly
- [ ] Planner and statistics refresh
- [ ] App resume/pause and failure paths tested

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-027: Implement idempotent study log and remaining workload transaction
- SF-025: Implement planner screens, review and session move workflow
- SF-022: Implement timer controller and manual study log input seam

Expected code/doc areas:
- lib/features/study_tracking/
- lib/features/planner/presentation/
- test/study_tracking/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-029 — Implement reminder preferences and Android notifications
Stable ID: SF-029 | Owner: M3 (Calendar, Availability & Notifications) | Sprint: S2
User stories: US-27, US-28

Objective: Implement reminder preferences and Android notifications

Implementation tasks:
- [ ] Build S26 and local reminder service for tasks, exams, lectures and sessions
- [ ] Handle permissions, stable IDs, timezone scheduling and update/cancel
- [ ] Reconcile on app start/boot where supported
- [ ] Document approximate alarm limitations

Acceptance criteria:
- [ ] Permission denial safe
- [ ] Reschedule/cancel prevents duplicates
- [ ] Reminders for valid events and preferences
- [ ] No other-user notification leak after logout
- [ ] Real Android smoke documented

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-014: Implement recurring timetable repository and class forms
- SF-015: Implement weekly availability and dated overrides
- SF-016: Implement daily detail and weekly academic calendar
- SF-023: Build settings and theme controls
- SF-024: Implement atomic planner repository and proposal revision checks

Expected code/doc areas:
- lib/features/notifications/
- lib/core/services/
- android/
- test/notifications/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-030 — Integrate missed-session and overdue notifications
Stable ID: SF-030 | Owner: M3 (Calendar, Availability & Notifications) | Sprint: S2
User stories: US-29

Objective: Integrate missed-session and overdue notifications

Implementation tasks:
- [ ] Detect missed and overdue states at safe evaluation points
- [ ] Respect preferences, deduplicate warnings/reminders
- [ ] Connect missed session to planner proposal workflow
- [ ] Update calendar with accepted plan and actual session state

Acceptance criteria:
- [ ] No duplicate reminder for same event
- [ ] Missed session triggers proposal, not silent overwrite
- [ ] Overdue calculated from real time
- [ ] User can disable reminders
- [ ] Calendar reflects accepted schedule

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-029: Implement reminder preferences and Android notifications
- SF-026: Wire adaptive replanning triggers and regression tests

Expected code/doc areas:
- lib/features/notifications/
- lib/features/calendar/
- test/notifications/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-031 — Implement course details and progress aggregation
Stable ID: SF-031 | Owner: M2 (Academic Management & Analytics) | Sprint: S2
User stories: US-05, US-31

Objective: Implement course details and progress aggregation

Implementation tasks:
- [ ] Build S07 course details and reactive tasks/classes/logs
- [ ] Derive course completion and study minutes
- [ ] Preserve archived history
- [ ] Link detail to task and class actions

Acceptance criteria:
- [ ] Course page shows associated data and correct progress including empty state
- [ ] Archived history retained
- [ ] No denormalized aggregate writes
- [ ] Tests validate counts and minutes

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-011: Implement course repository and management screens
- SF-012: Implement academic task repository and transactional CRUD
- SF-014: Implement recurring timetable repository and class forms
- SF-027: Implement idempotent study log and remaining workload transaction

Expected code/doc areas:
- lib/features/courses/presentation/
- lib/features/statistics/domain/
- test/courses/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-032 — Implement study statistics screen and derived analytics
Stable ID: SF-032 | Owner: M2 (Academic Management & Analytics) | Sprint: S2
User stories: US-31, US-32

Objective: Implement study statistics screen and derived analytics

Implementation tasks:
- [ ] Build S23 completion, overdue, daily/course study minutes, planned versus completed
- [ ] Define metric denominators/time-window rules
- [ ] Query accepted sessions and actual logs
- [ ] Charts and empty state

Acceptance criteria:
- [ ] Metrics match deterministic fixtures
- [ ] Actual study hours from logs without double-counting
- [ ] Completed/overdue accurate
- [ ] Theme and filters usable
- [ ] No fake statistics for new account

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-027: Implement idempotent study log and remaining workload transaction
- SF-024: Implement atomic planner repository and proposal revision checks
- SF-031: Implement course details and progress aggregation

Expected code/doc areas:
- lib/features/statistics/
- test/statistics/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-033 — Implement reactive student dashboard and navigation shortcuts
Stable ID: SF-033 | Owner: M1 (Team Lead / Core & Auth) | Sprint: S2
User stories: US-30

Objective: Implement reactive student dashboard and navigation shortcuts

Implementation tasks:
- [ ] Build S05 using derived Riverpod state for classes, deadlines, overdue, progress and next session
- [ ] Wire quick Add/Scan/Plan and statistics/profile actions
- [ ] Handle partial loading and empty accounts

Acceptance criteria:
- [ ] Dashboard reflects task/calendar/planner/log changes without duplicate data
- [ ] Quick actions open correct screens
- [ ] New account displays useful empty state
- [ ] UI and theme tests pass

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-013: Implement task list, details, forms, search and filters
- SF-016: Implement daily detail and weekly academic calendar
- SF-025: Implement planner screens, review and session move workflow
- SF-031: Implement course details and progress aggregation
- SF-032: Implement study statistics screen and derived analytics
- SF-009: Implement email registration, login and logout

Expected code/doc areas:
- lib/features/dashboard/
- lib/app/
- test/dashboard/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-034 — Integrate authentication, onboarding and all module routes
Stable ID: SF-034 | Owner: M1 (Team Lead / Core & Auth) | Sprint: S2
User stories: US-01, US-02, US-03, US-30, US-33, US-34

Objective: Integrate authentication, onboarding and all module routes

Implementation tasks:
- [ ] Integrate branches and verify dependency contracts
- [ ] Check real feature screens replace placeholders
- [ ] Validate login/logout and per-user provider disposal
- [ ] Wire explicit demo fixtures only for testing

Acceptance criteria:
- [ ] All 26 views reachable through intended navigation
- [ ] No placeholder advertised as implemented
- [ ] Two-account switch test passes
- [ ] Integrated smoke flow passes or blockers recorded
- [ ] No duplicate Firebase setup

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-010: Implement profile and first-time setup flow
- SF-013: Implement task list, details, forms, search and filters
- SF-016: Implement daily detail and weekly academic calendar
- SF-021: Implement Dart single-task parsing and editable review
- SF-025: Implement planner screens, review and session move workflow
- SF-028: Integrate focus timer and manual logging with planned sessions
- SF-029: Implement reminder preferences and Android notifications
- SF-032: Implement study statistics screen and derived analytics
- SF-033: Implement reactive student dashboard and navigation shortcuts

Expected code/doc areas:
- lib/app/
- lib/features/
- integration_test/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-035 — Harden task/course lifecycle and Firestore validation rules
Stable ID: SF-035 | Owner: M2 (Academic Management & Analytics) | Sprint: S2
User stories: US-04, US-06, US-07, US-08, US-09

Objective: Harden task/course lifecycle and Firestore validation rules

Implementation tasks:
- [ ] Coordinate with M1 on rule changes
- [ ] Enforce payload types/enums/ownership and reference checks as practical
- [ ] Preserve history for archive/soft-delete and completion
- [ ] Test revision behavior and invalid mutations

Acceptance criteria:
- [ ] Owner CRUD allowed, unauthorized/cross-user/invalid mutations denied
- [ ] History retained
- [ ] Planning-affecting mutations update revision
- [ ] Constraints not enforceable by rules documented accurately

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-012: Implement academic task repository and transactional CRUD
- SF-024: Implement atomic planner repository and proposal revision checks
- SF-027: Implement idempotent study log and remaining workload transaction
- SF-031: Implement course details and progress aggregation

Expected code/doc areas:
- firestore.rules
- firestore.indexes.json
- test/security/
- lib/features/tasks/data/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.

## StudyFlow Sprint 3 - QA & Release
2026-12-16 to 2026-12-18 inclusive (Africa/Cairo). Regression, security, Android verification and submission-ready package

| ID | Task | Owner | Waits for | SP |
|---|---|---|---|---:|
| SF-036 | Run full scheduling regression and edge-case QA | M4 | SF-026, SF-028, SF-035 | 3 |
| SF-037 | Run real Android OCR and study tracking QA | M5 | SF-028, SF-034 | 3 |
| SF-038 | Run Android calendar, reminders and timezone QA | M3 | SF-030, SF-034 | 3 |
| SF-039 | Verify academic flows, analytics and data-isolation tests | M2 | SF-032, SF-034, SF-035 | 3 |
| SF-040 | Run end-to-end acceptance and CI release gate | M1 | SF-034, SF-036, SF-037, SF-038, SF-039 | 5 |
| SF-041 | Prepare APK, submission documentation and demo handoff | M1 | SF-040 | 3 |

### SF-036 — Run full scheduling regression and edge-case QA
Stable ID: SF-036 | Owner: M4 (Smart Planner & Engine) | Sprint: S3
User stories: Foundation / QA / Delivery

Objective: Run full scheduling regression and edge-case QA

Implementation tasks:
- [ ] Execute TC-01–18 and extra minute-boundary/partial deadline/pinned break/DST/duplicate-log scenarios
- [ ] Correct blocking defects
- [ ] Record actual test commands and results

Acceptance criteria:
- [ ] All required engine tests pass or explicit blocker prevents release
- [ ] No silent replacement or over-allocation
- [ ] Reproducible fixtures checked in
- [ ] Test evidence recorded

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-026: Wire adaptive replanning triggers and regression tests
- SF-028: Integrate focus timer and manual logging with planned sessions
- SF-035: Harden task/course lifecycle and Firestore validation rules

Expected code/doc areas:
- test/planner/
- docs/TEST_RESULTS.md
- lib/features/planner/

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-037 — Run real Android OCR and study tracking QA
Stable ID: SF-037 | Owner: M5 (OCR & Study Tracking) | Sprint: S3
User stories: Foundation / QA / Delivery

Objective: Run real Android OCR and study tracking QA

Implementation tasks:
- [ ] Test camera/gallery cancellation, denied permission, unreadable/missing-deadline images, review and save
- [ ] Test timer pause/resume/background and duplicate finish
- [ ] Check image cleanup and failure handling

Acceptance criteria:
- [ ] Device/emulator and OS documented
- [ ] Actual results and failures recorded
- [ ] No duplicate logs or invented OCR fields
- [ ] Blocking defects fixed or reported

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-028: Integrate focus timer and manual logging with planned sessions
- SF-034: Integrate authentication, onboarding and all module routes

Expected code/doc areas:
- integration_test/
- test/scanner/
- test/study_tracking/
- docs/TEST_RESULTS.md

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-038 — Run Android calendar, reminders and timezone QA
Stable ID: SF-038 | Owner: M3 (Calendar, Availability & Notifications) | Sprint: S3
User stories: Foundation / QA / Delivery

Objective: Run Android calendar, reminders and timezone QA

Implementation tasks:
- [ ] Exercise recurring events, override, permission denial, local notification update/cancel and missed sessions
- [ ] Test day rollover/timezone and app lifecycle
- [ ] Confirm no other-account reminders

Acceptance criteria:
- [ ] Android results documented
- [ ] Date/time boundaries and notification preference respected
- [ ] Known OS limitations disclosed
- [ ] Blocking defects fixed or reported

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-030: Integrate missed-session and overdue notifications
- SF-034: Integrate authentication, onboarding and all module routes

Expected code/doc areas:
- test/calendar/
- test/notifications/
- integration_test/
- docs/TEST_RESULTS.md

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-039 — Verify academic flows, analytics and data-isolation tests
Stable ID: SF-039 | Owner: M2 (Academic Management & Analytics) | Sprint: S3
User stories: Foundation / QA / Delivery

Objective: Verify academic flows, analytics and data-isolation tests

Implementation tasks:
- [ ] Run course/task CRUD/archive/filter, overdue and workload fixtures
- [ ] Validate analytics against logs and plans
- [ ] Run emulator owner/other-user/unauthenticated tests
- [ ] Fix any blockers

Acceptance criteria:
- [ ] Expected metric fixtures pass
- [ ] Soft-delete/archival preserve history
- [ ] Cross-account access denied
- [ ] Actual evidence captured
- [ ] No unauthorized test-mode rules

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-032: Implement study statistics screen and derived analytics
- SF-034: Integrate authentication, onboarding and all module routes
- SF-035: Harden task/course lifecycle and Firestore validation rules

Expected code/doc areas:
- test/courses/
- test/tasks/
- test/statistics/
- test/security/
- docs/TEST_RESULTS.md

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-040 — Run end-to-end acceptance and CI release gate
Stable ID: SF-040 | Owner: M1 (Team Lead / Core & Auth) | Sprint: S3
User stories: Foundation / QA / Delivery

Objective: Run end-to-end acceptance and CI release gate

Implementation tasks:
- [ ] Run formatter, analyzer, unit/widget and available integration/emulator tests
- [ ] Exercise register→course→task/scan→plan→review→study→analytics
- [ ] Test dark mode, logout, empty/error states
- [ ] Review open blockers and merge approved release PR

Acceptance criteria:
- [ ] Commands and results recorded
- [ ] No unresolved release-blocking defects or false pass claims
- [ ] Review by second team member
- [ ] Stable commit on main only after approvals

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-034: Integrate authentication, onboarding and all module routes
- SF-036: Run full scheduling regression and edge-case QA
- SF-037: Run real Android OCR and study tracking QA
- SF-038: Run Android calendar, reminders and timezone QA
- SF-039: Verify academic flows, analytics and data-isolation tests

Expected code/doc areas:
- integration_test/
- .github/workflows/
- docs/TEST_RESULTS.md
- docs/RELEASE_CHECKLIST.md

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.


### SF-041 — Prepare APK, submission documentation and demo handoff
Stable ID: SF-041 | Owner: M1 (Team Lead / Core & Auth) | Sprint: S3
User stories: Foundation / QA / Delivery

Objective: Prepare APK, submission documentation and demo handoff

Implementation tasks:
- [ ] Build authorized Android release or document debug/release signing limitation
- [ ] Verify artifact install and checksum
- [ ] Consolidate project report, screenshots, tests, presentation/demo outline and member contributions
- [ ] Tag reviewed version and record Jira status

Acceptance criteria:
- [ ] APK path/hash and install result recorded or blocker explicit
- [ ] Demo guide reproducible
- [ ] Required docs/presentation outline ready for team review
- [ ] No private credentials in artifacts
- [ ] Internal delivery by Dec 18

WAITS FOR (hard blockers; map to actual Jira keys):
- SF-040: Run end-to-end acceptance and CI release gate

Expected code/doc areas:
- docs/DEMO_GUIDE.md
- docs/RELEASE_CHECKLIST.md
- docs/CONTRIBUTIONS.md
- README.md

Definition of Done:
- [ ] All listed acceptance criteria met with evidence or explicitly blocked.
- [ ] Relevant formatter, analyzer and tests run; no unverified claims.
- [ ] Reviewed PR to develop (release PR to main only when applicable), Jira key included.
- [ ] Update changed contracts/docs and link PR/test evidence to Jira.

