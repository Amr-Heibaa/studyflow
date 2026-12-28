# StudyFlow — Team distribution

Approved by the team lead on 2026-12-01. Jira assignee is the source of truth for ownership; `docs/planning/JIRA_MAPPING.json` mirrors it (`tasks[].owner`, `tasks[].assignee`).

Updated 2026-12-26 to match live Jira: SFP-24, SFP-25, SFP-27 and SFP-37 moved from M5 to M1 on 2026-12-24.

## Members
| Role | Person (Jira) | Responsibility | Jira label |
|---|---|---|---|
| M1 — **team lead** | Amr Heiba | Team lead · scaffold, app shell/theme, auth, OCR scanner and parser, settings, dashboard, integration, release, code review & merges | `m1-core-auth` |
| M2 | Abdallah ELSayed | Courses, tasks, planner repository (transactions), statistics, Firestore rules, academic QA | `m2-academic-analytics` |
| M3 | Abdelrahman Selim | Firebase/emulator setup, onboarding & profile, timetable, availability, calendar, notifications | `m3-calendar-notifications` |
| M4 | Sayed Abdo | Pure scheduling engine, planner UI, adaptive replanning, course progress, engine QA | `m4-smart-planner` |
| M5 | George Bassem | OCR feasibility, focus timer & study logging, Android QA | `m5-ocr-tracking` |

GitHub accounts: only the lead's (`Amr-Heibaa`) is known; others are added when they join the repository as collaborators.

## Distribution (current)
| Role | Person | Jira keys | Tasks | SP | SP per sprint S0 / S1 / S2 / S3 |
|---|---|---|---:|---:|---|
| M1 (lead) | Amr Heiba | SFP-5, SFP-11, SFP-12, SFP-13, SFP-24, SFP-25, SFP-27, SFP-37, SFP-38, SFP-44, SFP-45 | 11 | 49 + leadership | 13 / 18 / 10 / 8 |
| M2 | Abdallah ELSayed | SFP-7, SFP-15, SFP-16, SFP-17, SFP-28, SFP-36, SFP-39, SFP-43 | 8 | 34 | 3 / 15 / 13 / 3 |
| M3 | Abdelrahman Selim | SFP-6, SFP-8, SFP-14, SFP-18, SFP-19, SFP-20, SFP-33, SFP-34, SFP-42 | 9 | 35 | 8 / 16 / 8 / 3 |
| M4 | Sayed Abdo | SFP-9, SFP-21, SFP-22, SFP-23, SFP-29, SFP-30, SFP-35, SFP-40 | 8 | 34 | 3 / 15 / 13 / 3 |
| M5 | George Bassem | SFP-10, SFP-26, SFP-31, SFP-32, SFP-41 | 5 | 17 | 3 / 3 / 8 / 3 |
| **Total** | | | **41** | **169** | 30 / 67 / 52 / 20 |

Story points are the provisional backlog estimates (kept in each Jira description; this business space has no story-point field). Rough effort estimate (not from the backlog): 1 SP ≈ 2.5 focused hours → ≈ 85–88 h each for M2–M4 and ≈ 43 h for M5; the lead ≈ 123 h of tasks plus ≈ 15–20 h of coordination, reviews, merges and integration.

The table covers the 41 backlog tasks. Issues created later (SFP-46 onwards) are tracked only in Jira.

### Why the 2026-12-01 distribution was balanced
This describes the original approved split (M1 7 tasks / 31 SP, M2 8 / 34, M3 9 / 35, M4 8 / 34, M5 9 / 35). After the 2026-12-24 changes, M1 carries 49 SP and M5 17 SP, so it no longer describes the current load.

- Developers are within 34–35 SP; the lead carries 31 SP plus leadership, with only 5 SP in each of S1 and S2 so reviews and integration don't stall.
- Everyone has development work in S0–S2 and a QA/verification task in S3.
- After SF-001, six Sprint 0 tasks run in parallel; Sprint 1 has four independent feature streams.
- Remaining structural risk: SF-017 → SF-018 → SF-019 (M4, 15 SP, sequential by design). M4 has no other Sprint 1 work.

### Ownership changes vs. the original backlog
The Jira description and `JIRA_BACKLOG.json` keep the original planning role (decision: descriptions unchanged); the **assignee** is the owner.

| Task | Planned → Owner | Reason |
|---|---|---|
| SFP-6 (SF-002) Configure Firebase and owner-scoped data foundation | M1 → **M3** | Unloads M1 in S0; M3 had only 3 SP in S0 and both start in parallel after SF-001 |
| SFP-14 (SF-010) Implement profile and first-time setup flow | M1 → **M3** | Onboarding is mostly availability/preferences, which M3 owns |
| SFP-27 (SF-023) Build settings and theme controls | M1 → **M5** | Settings hold session/break lengths used by M5's timer; theme tokens stay with M1 (SF-007) |
| SFP-28 (SF-024) Implement atomic planner repository and proposal revision checks | M4 → **M2** | M2 already builds the same transaction pattern in SF-012; breaks M4's S2 chain |
| SFP-35 (SF-031) Implement course details and progress aggregation | M2 → **M4** | Derived progress calculation; balances M2/M4 points |
| SFP-37 (SF-033) Implement reactive student dashboard and navigation shortcuts | M1 → **M5** | Frees M1 in S2 for integration (SF-034) and reviews |

The table above is the 2026-12-01 redistribution. Later changes, from the Jira history:

| Task | Planned → 2026-12-01 → Current (2026-12-24) | Implementation |
|---|---|---|
| SFP-24 (SF-020) Implement English image capture and on-device OCR | M5 → M5 → **M1** | Merged, PR #30 by M1, approved by M2 |
| SFP-25 (SF-021) Implement Dart single-task parsing and editable review | M5 → M5 → **M1** | Merged, PR #31 by M1, approved by M2 |
| SFP-27 (SF-023) Build settings and theme controls | M1 → M5 → **M1** | Merged, PR #36 by M1, approved by M3 |
| SFP-37 (SF-033) Implement reactive student dashboard and navigation shortcuts | M1 → M5 → **M1** | In review, PR #50 by M1 |

### Critical path owners
SF-001 (M1) → SF-002 (M3) → SF-008 (M1) → SF-017 → SF-018 → SF-019 (M4) → SF-024 (M2) → SF-025 (M4) → SF-033 (M1) → SF-034 (M1) → SF-037 (M5) → SF-040 → SF-041 (M1).

## Review responsibilities
| Change | Required reviewer |
|---|---|
| `lib/models/`, repository interfaces, `DATABASE_DESIGN.md`, Firestore rules | M1 + owner of the affected model |
| Firebase/emulator setup (SF-002) | M1 + M2 (rules owner) |
| Planner engine (`features/planner/domain/`) | M4 + M3 (availability inputs) |
| Planner repository / acceptance transaction (SF-024) | M2 + M4 |
| Study log transaction (`study_tracking/data`) | M5 + M4 (workload/replanning impact) |
| Settings (SF-023) | M1 + M3 (availability, notification prefs) + M5 (timer lengths) |
| Dashboard (SF-033) | M1 (owner) + one other member, because the author cannot approve their own PR |
| Notifications | M3 + M1 |
| Navigation/app shell/theme, CI, dependencies, `pubspec.yaml` | M1 |

## Cross-team seams
- M2 task/course models and repositories → M3 calendar, M4 planner input, M1 OCR save, M5 logs, M1 dashboard.
- M3 availability/classes/settings contract → M4 free-time engine; M3 Firebase setup → everyone.
- M4 engine output → M2 planner repository (acceptance) → M3 calendar/reminders, M5 timer, M1 dashboard.
- M5 study logs → M4 replanning, M2 statistics, M4 course progress.

## Work per member
<!-- GEN:ROLES -->
### M1 — Amr Heiba
11 tasks · 49 SP · per sprint: S0 13, S1 18, S2 10, S3 8

- **SFP-5 (SF-001)** [S0] Initialize repository and verified Flutter Android scaffold
- **SFP-11 (SF-007)** [S0] Implement shared app shell, theme and auth navigation seam
- **SFP-12 (SF-008)** [S0] Review shared contracts and publish foundation baseline
- **SFP-13 (SF-009)** [S1] Implement email registration, login and logout — US-01, US-02
- **SFP-24 (SF-020)** [S1] Implement English image capture and on-device OCR — US-20, US-21, US-23
- **SFP-25 (SF-021)** [S1] Implement Dart single-task parsing and editable review — US-21, US-22, US-23
- **SFP-27 (SF-023)** [S1] Build settings and theme controls — US-33, US-34
- **SFP-37 (SF-033)** [S2] Implement reactive student dashboard and navigation shortcuts — US-30
- **SFP-38 (SF-034)** [S2] Integrate authentication, onboarding and all module routes — US-01, US-02, US-03, US-30, US-33, US-34
- **SFP-44 (SF-040)** [S3] Run end-to-end acceptance and CI release gate
- **SFP-45 (SF-041)** [S3] Prepare APK, submission documentation and demo handoff

### M2 — Abdallah ELSayed
8 tasks · 34 SP · per sprint: S0 3, S1 15, S2 13, S3 3

- **SFP-7 (SF-003)** [S0] Define shared student, course and task models/contracts
- **SFP-15 (SF-011)** [S1] Implement course repository and management screens — US-04, US-06
- **SFP-16 (SF-012)** [S1] Implement academic task repository and transactional CRUD — US-07, US-08, US-09
- **SFP-17 (SF-013)** [S1] Implement task list, details, forms, search and filters — US-07, US-08, US-09, US-10
- **SFP-28 (SF-024)** [S2] Implement atomic planner repository and proposal revision checks — US-18
- **SFP-36 (SF-032)** [S2] Implement study statistics screen and derived analytics — US-31, US-32
- **SFP-39 (SF-035)** [S2] Harden task/course lifecycle and Firestore validation rules — US-04, US-06, US-07, US-08, US-09
- **SFP-43 (SF-039)** [S3] Verify academic flows, analytics and data-isolation tests

### M3 — Abdelrahman Selim
9 tasks · 35 SP · per sprint: S0 8, S1 16, S2 8, S3 3

- **SFP-6 (SF-002)** [S0] Configure Firebase and owner-scoped data foundation
- **SFP-8 (SF-004)** [S0] Define calendar, availability and settings contracts
- **SFP-14 (SF-010)** [S1] Implement profile and first-time setup flow — US-03
- **SFP-18 (SF-014)** [S1] Implement recurring timetable repository and class forms — US-11
- **SFP-19 (SF-015)** [S1] Implement weekly availability and dated overrides — US-13, US-14
- **SFP-20 (SF-016)** [S1] Implement daily detail and weekly academic calendar — US-12
- **SFP-33 (SF-029)** [S2] Implement reminder preferences and Android notifications — US-27, US-28
- **SFP-34 (SF-030)** [S2] Integrate missed-session and overdue notifications — US-29
- **SFP-42 (SF-038)** [S3] Run Android calendar, reminders and timezone QA

### M4 — Sayed Abdo
8 tasks · 34 SP · per sprint: S0 3, S1 15, S2 13, S3 3

- **SFP-9 (SF-005)** [S0] Define planner domain interfaces and test fixtures
- **SFP-21 (SF-017)** [S1] Implement free-time and conflict validation engine — US-15, US-19
- **SFP-22 (SF-018)** [S1] Implement hybrid scoring and deadline protection — US-16, US-17
- **SFP-23 (SF-019)** [S1] Implement initial pure Dart rolling study plan generator — US-15, US-17
- **SFP-29 (SF-025)** [S2] Implement planner screens, review and session move workflow — US-15, US-17, US-18, US-19
- **SFP-30 (SF-026)** [S2] Wire adaptive replanning triggers and regression tests — US-18, US-19
- **SFP-35 (SF-031)** [S2] Implement course details and progress aggregation — US-05, US-31
- **SFP-40 (SF-036)** [S3] Run full scheduling regression and edge-case QA

### M5 — George Bassem
5 tasks · 17 SP · per sprint: S0 3, S1 3, S2 8, S3 3

- **SFP-10 (SF-006)** [S0] Verify Android OCR and define study log contract
- **SFP-26 (SF-022)** [S1] Implement timer controller and manual study log input seam — US-24, US-25
- **SFP-31 (SF-027)** [S2] Implement idempotent study log and remaining workload transaction — US-25, US-26
- **SFP-32 (SF-028)** [S2] Integrate focus timer and manual logging with planned sessions — US-24, US-25, US-26
- **SFP-41 (SF-037)** [S3] Run real Android OCR and study tracking QA

<!-- /GEN:ROLES -->
