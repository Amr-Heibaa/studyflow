# StudyFlow — Team distribution

## Members
**Pending**: the owner has not yet confirmed which person holds each role. Until then Jira issues are **unassigned** and carry role labels `m1-core-auth`, `m2-academic-analytics`, `m3-calendar-notifications`, `m4-smart-planner`, `m5-ocr-tracking`. When confirmed, fill this table (GitHub login + display name only, no emails or account IDs here) and the setup agent/lead assigns the issues.

| Role | Responsibility | Person | GitHub | Jira assignee set |
|---|---|---|---|---|
| M1 | Team lead · core, app shell, auth, profile, onboarding, dashboard, settings, integration, release | _pending_ | _pending_ | no |
| M2 | Academic management (courses, tasks) · statistics/analytics · security rules | _pending_ | _pending_ | no |
| M3 | Timetable/calendar · availability · notifications | _pending_ | _pending_ | no |
| M4 | Smart planner: pure scheduling engine, planner repository/UI, replanning | _pending_ | _pending_ | no |
| M5 | OCR scanner · focus timer · study logging/workload | _pending_ | _pending_ | no |

## Review responsibilities
| Change | Required reviewer |
|---|---|
| `lib/models/`, repository interfaces, `DATABASE_DESIGN.md`, Firestore rules | M1 + owner of the affected model (M2/M3/M4/M5) |
| Planner engine (`features/planner/domain/`) | M4 + one other (suggest M3: availability inputs) |
| Study log transaction (`study_tracking/data`) | M5 + M4 (workload/replanning impact) |
| Notifications | M3 + M1 |
| Navigation/app shell/theme | M1 |
| CI, dependencies, `pubspec.yaml` | M1 |

## Cross-team seams
- M2 task/course models → used by M3 (calendar), M4 (planner input), M5 (OCR save, logs), M1 (dashboard).
- M3 availability/classes → M4 free-time engine.
- M5 study logs → M4 replanning, M2 statistics.
- M4 accepted sessions → M3 calendar/reminders, M5 timer, M1 dashboard.

## Work per role (from the backlog)
<!-- GEN:ROLES -->
### M1 — Team Lead / Core & Auth
11 tasks · 47 SP · per sprint: S0 18, S1 11, S2 10, S3 8

- **SFP-5 (SF-001)** [S0] Initialize repository and verified Flutter Android scaffold
- **SFP-6 (SF-002)** [S0] Configure Firebase and owner-scoped data foundation
- **SFP-11 (SF-007)** [S0] Implement shared app shell, theme and auth navigation seam
- **SFP-12 (SF-008)** [S0] Review shared contracts and publish foundation baseline
- **SFP-13 (SF-009)** [S1] Implement email registration, login and logout — US-01, US-02
- **SFP-14 (SF-010)** [S1] Implement profile and first-time setup flow — US-03
- **SFP-27 (SF-023)** [S1] Build settings and theme controls — US-33, US-34
- **SFP-37 (SF-033)** [S2] Implement reactive student dashboard and navigation shortcuts — US-30
- **SFP-38 (SF-034)** [S2] Integrate authentication, onboarding and all module routes — US-01, US-02, US-03, US-30, US-33, US-34
- **SFP-44 (SF-040)** [S3] Run end-to-end acceptance and CI release gate
- **SFP-45 (SF-041)** [S3] Prepare APK, submission documentation and demo handoff

### M2 — Academic Management & Analytics
8 tasks · 32 SP · per sprint: S0 3, S1 15, S2 11, S3 3

- **SFP-7 (SF-003)** [S0] Define shared student, course and task models/contracts
- **SFP-15 (SF-011)** [S1] Implement course repository and management screens — US-04, US-06
- **SFP-16 (SF-012)** [S1] Implement academic task repository and transactional CRUD — US-07, US-08, US-09
- **SFP-17 (SF-013)** [S1] Implement task list, details, forms, search and filters — US-07, US-08, US-09, US-10
- **SFP-35 (SF-031)** [S2] Implement course details and progress aggregation — US-05, US-31
- **SFP-36 (SF-032)** [S2] Implement study statistics screen and derived analytics — US-31, US-32
- **SFP-39 (SF-035)** [S2] Harden task/course lifecycle and Firestore validation rules — US-04, US-06, US-07, US-08, US-09
- **SFP-43 (SF-039)** [S3] Verify academic flows, analytics and data-isolation tests

### M3 — Calendar, Availability & Notifications
7 tasks · 27 SP · per sprint: S0 3, S1 13, S2 8, S3 3

- **SFP-8 (SF-004)** [S0] Define calendar, availability and settings contracts
- **SFP-18 (SF-014)** [S1] Implement recurring timetable repository and class forms — US-11
- **SFP-19 (SF-015)** [S1] Implement weekly availability and dated overrides — US-13, US-14
- **SFP-20 (SF-016)** [S1] Implement daily detail and weekly academic calendar — US-12
- **SFP-33 (SF-029)** [S2] Implement reminder preferences and Android notifications — US-27, US-28
- **SFP-34 (SF-030)** [S2] Integrate missed-session and overdue notifications — US-29
- **SFP-42 (SF-038)** [S3] Run Android calendar, reminders and timezone QA

### M4 — Smart Planner & Engine
8 tasks · 36 SP · per sprint: S0 3, S1 15, S2 15, S3 3

- **SFP-9 (SF-005)** [S0] Define planner domain interfaces and test fixtures
- **SFP-21 (SF-017)** [S1] Implement free-time and conflict validation engine — US-15, US-19
- **SFP-22 (SF-018)** [S1] Implement hybrid scoring and deadline protection — US-16, US-17
- **SFP-23 (SF-019)** [S1] Implement initial pure Dart rolling study plan generator — US-15, US-17
- **SFP-28 (SF-024)** [S2] Implement atomic planner repository and proposal revision checks — US-18
- **SFP-29 (SF-025)** [S2] Implement planner screens, review and session move workflow — US-15, US-17, US-18, US-19
- **SFP-30 (SF-026)** [S2] Wire adaptive replanning triggers and regression tests — US-18, US-19
- **SFP-40 (SF-036)** [S3] Run full scheduling regression and edge-case QA

### M5 — OCR & Study Tracking
7 tasks · 27 SP · per sprint: S0 3, S1 13, S2 8, S3 3

- **SFP-10 (SF-006)** [S0] Verify Android OCR and define study log contract
- **SFP-24 (SF-020)** [S1] Implement English image capture and on-device OCR — US-20, US-21, US-23
- **SFP-25 (SF-021)** [S1] Implement Dart single-task parsing and editable review — US-21, US-22, US-23
- **SFP-26 (SF-022)** [S1] Implement timer controller and manual study log input seam — US-24, US-25
- **SFP-31 (SF-027)** [S2] Implement idempotent study log and remaining workload transaction — US-25, US-26
- **SFP-32 (SF-028)** [S2] Integrate focus timer and manual logging with planned sessions — US-24, US-25, US-26
- **SFP-41 (SF-037)** [S3] Run real Android OCR and study tracking QA

<!-- /GEN:ROLES -->
