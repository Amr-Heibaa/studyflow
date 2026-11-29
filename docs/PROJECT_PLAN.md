# StudyFlow — Project plan

- Internal completion: **18 Dec 2026**. Submission window: **19–22 Dec 2026**. Time zone: Africa/Cairo.
- Jira: Scrum project on a dedicated site (**pending**) — board link and sprint IDs in `planning/JIRA_MAPPING.json`.
- 41 tasks, 4 sprints, 130 direct blocking dependencies, US-01–US-34 covered. Story points are relative estimates, not verified effort.

## Git ↔ Jira workflow
| Step | Git | Jira |
|---|---|---|
| Pick up | branch `feature/<KEY>-<n>-slug` from `develop` | To Do → In Progress (only if all *is blocked by* issues are Done) |
| Work | commits prefixed `<KEY>-<n>:` | — |
| Review | PR to `develop`, CI green, ≥1 reviewer (lead for shared contracts) | In Progress → In Review |
| Verify | emulator/device checks for UI, camera, notifications | → Testing (if the board has it) |
| Finish | PR merged | → Done (acceptance criteria evidenced) |
| Release | lead opens `develop → main` release PR at sprint end | sprint closed by lead |

Jira itself does not block transitions based on links. **The dependency gate is a human/agent check**: before starting, confirm every blocker is Done and merged.

## Dependency gates
- Nothing in Sprint 1 can start until **SF-008** (foundation baseline review) is Done — it waits on all other Sprint 0 tasks.
- SF-001 unblocks all other Sprint 0 tasks.
- Critical path to release: SF-001 → SF-002/003/004/005/006/007 → SF-008 → feature tasks → SF-034 (integration) → QA SF-036–039 → SF-040 (release gate) → SF-041 (APK/submission).
- Same-sprint dependencies exist (54 of 130 links); plan the order inside each sprint accordingly.

## Sprints
<!-- GEN:SPRINTS -->
### StudyFlow Sprint 0 - Foundation
**2026-11-30 → 2026-12-02** (inclusive, Africa/Cairo) · Jira sprint ID: pending · 8 tasks · 30 SP

Goal: Runnable Android scaffold, shared contracts, safe Firebase/emulator and integration seams

| Task | Title | Role | Blocked by | SP |
|---|---|---|---|---:|
| SF-001 | Initialize repository and verified Flutter Android scaffold | M1 | — | 5 |
| SF-002 | Configure Firebase and owner-scoped data foundation | M1 | SF-001 | 5 |
| SF-003 | Define shared student, course and task models/contracts | M2 | SF-001 | 3 |
| SF-004 | Define calendar, availability and settings contracts | M3 | SF-001 | 3 |
| SF-005 | Define planner domain interfaces and test fixtures | M4 | SF-001 | 3 |
| SF-006 | Verify Android OCR and define study log contract | M5 | SF-001 | 3 |
| SF-007 | Implement shared app shell, theme and auth navigation seam | M1 | SF-001 | 5 |
| SF-008 | Review shared contracts and publish foundation baseline | M1 | SF-002, SF-003, SF-004, SF-005, SF-006, SF-007 | 3 |

### StudyFlow Sprint 1 - Core Features
**2026-12-03 → 2026-12-09** (inclusive, Africa/Cairo) · Jira sprint ID: pending · 15 tasks · 67 SP

Goal: Academic organizer, time management, engine baseline and OCR review

| Task | Title | Role | Blocked by | SP |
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

### StudyFlow Sprint 2 - Integration & Smart Features
**2026-12-10 → 2026-12-15** (inclusive, Africa/Cairo) · Jira sprint ID: pending · 12 tasks · 52 SP

Goal: Complete smart plan, tracking, analytics, reminders and integrated flows

| Task | Title | Role | Blocked by | SP |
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

### StudyFlow Sprint 3 - QA & Release
**2026-12-16 → 2026-12-18** (inclusive, Africa/Cairo) · Jira sprint ID: pending · 6 tasks · 20 SP

Goal: Regression, security, Android verification and submission-ready package

| Task | Title | Role | Blocked by | SP |
|---|---|---|---|---:|
| SF-036 | Run full scheduling regression and edge-case QA | M4 | SF-026, SF-028, SF-035 | 3 |
| SF-037 | Run real Android OCR and study tracking QA | M5 | SF-028, SF-034 | 3 |
| SF-038 | Run Android calendar, reminders and timezone QA | M3 | SF-030, SF-034 | 3 |
| SF-039 | Verify academic flows, analytics and data-isolation tests | M2 | SF-032, SF-034, SF-035 | 3 |
| SF-040 | Run end-to-end acceptance and CI release gate | M1 | SF-034, SF-036, SF-037, SF-038, SF-039 | 5 |
| SF-041 | Prepare APK, submission documentation and demo handoff | M1 | SF-040 | 3 |

<!-- /GEN:SPRINTS -->
