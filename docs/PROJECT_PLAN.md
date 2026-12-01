# StudyFlow — Project plan

- Internal completion: **18 Dec 2026**. Submission window: **19–22 Dec 2026**. Time zone: Africa/Cairo.
- Jira: business space **SFP** (same structure as ClearQuery) — board: https://miuegypt-team-jc11ixpq.atlassian.net/jira/core/projects/SFP/board · sprints are the Workstreams SFP-1…SFP-4 (each task's parent) · statuses To Do / In Progress / Done · keys in `planning/JIRA_MAPPING.json`.
- 41 tasks, 4 sprints, 130 direct blocking dependencies, US-01–US-34 covered. Story points are relative estimates, not verified effort.

## Git ↔ Jira workflow
| Step | Git | Jira |
|---|---|---|
| Pick up | branch `feature/SFP-<n>-slug` from `develop` | To Do → In Progress (only if all *is blocked by* issues are Done) |
| Work | commits prefixed `SFP-<n>:` | — |
| Review | PR to `develop`, CI green, ≥1 reviewer (lead for shared contracts); add the PR link as a Jira comment | stays In Progress |
| Verify | emulator/device checks for UI, camera, notifications | stays In Progress |
| Finish | PR merged | → Done (acceptance criteria evidenced) |
| Release | lead opens `develop → main` release PR at sprint end | sprint Workstream (SFP-1…4) → Done by lead |

Jira itself does not block transitions based on links. **The dependency gate is a human/agent check**: before starting, confirm every blocker is Done and merged.

## Dependency gates
- Nothing in Sprint 1 can start until **SF-008** (foundation baseline review) is Done — it waits on all other Sprint 0 tasks.
- SF-001 unblocks all other Sprint 0 tasks.
- Critical path to release: SF-001 → SF-002/003/004/005/006/007 → SF-008 → feature tasks → SF-034 (integration) → QA SF-036–039 → SF-040 (release gate) → SF-041 (APK/submission).
- Same-sprint dependencies exist (54 of 130 links); plan the order inside each sprint accordingly.

## Sprints
<!-- GEN:SPRINTS -->
### StudyFlow Sprint 0 - Foundation
**2026-11-30 → 2026-12-02** (inclusive, Africa/Cairo) · Jira Workstream: SFP-1 · 8 tasks · 30 SP

Goal: Runnable Android scaffold, shared contracts, safe Firebase/emulator and integration seams

| Task | Title | Owner | Blocked by | SP |
|---|---|---|---|---:|
| SFP-5 (SF-001) | Initialize repository and verified Flutter Android scaffold | M1 Amr Heiba | — | 5 |
| SFP-6 (SF-002) | Configure Firebase and owner-scoped data foundation | M3 Abdelrahman Selim | SFP-5 (SF-001) | 5 |
| SFP-7 (SF-003) | Define shared student, course and task models/contracts | M2 Abdallah ELSayed | SFP-5 (SF-001) | 3 |
| SFP-8 (SF-004) | Define calendar, availability and settings contracts | M3 Abdelrahman Selim | SFP-5 (SF-001) | 3 |
| SFP-9 (SF-005) | Define planner domain interfaces and test fixtures | M4 Sayed Abdo | SFP-5 (SF-001) | 3 |
| SFP-10 (SF-006) | Verify Android OCR and define study log contract | M5 George Bassem | SFP-5 (SF-001) | 3 |
| SFP-11 (SF-007) | Implement shared app shell, theme and auth navigation seam | M1 Amr Heiba | SFP-5 (SF-001) | 5 |
| SFP-12 (SF-008) | Review shared contracts and publish foundation baseline | M1 Amr Heiba | SFP-6 (SF-002), SFP-7 (SF-003), SFP-8 (SF-004), SFP-9 (SF-005), SFP-10 (SF-006), SFP-11 (SF-007) | 3 |

### StudyFlow Sprint 1 - Core Features
**2026-12-03 → 2026-12-09** (inclusive, Africa/Cairo) · Jira Workstream: SFP-2 · 15 tasks · 67 SP

Goal: Academic organizer, time management, engine baseline and OCR review

| Task | Title | Owner | Blocked by | SP |
|---|---|---|---|---:|
| SFP-13 (SF-009) | Implement email registration, login and logout | M1 Amr Heiba | SFP-6 (SF-002), SFP-11 (SF-007), SFP-12 (SF-008) | 5 |
| SFP-14 (SF-010) | Implement profile and first-time setup flow | M3 Abdelrahman Selim | SFP-13 (SF-009), SFP-7 (SF-003), SFP-8 (SF-004) | 3 |
| SFP-15 (SF-011) | Implement course repository and management screens | M2 Abdallah ELSayed | SFP-12 (SF-008), SFP-7 (SF-003), SFP-6 (SF-002) | 5 |
| SFP-16 (SF-012) | Implement academic task repository and transactional CRUD | M2 Abdallah ELSayed | SFP-12 (SF-008), SFP-7 (SF-003), SFP-6 (SF-002), SFP-15 (SF-011) | 5 |
| SFP-17 (SF-013) | Implement task list, details, forms, search and filters | M2 Abdallah ELSayed | SFP-16 (SF-012), SFP-11 (SF-007) | 5 |
| SFP-18 (SF-014) | Implement recurring timetable repository and class forms | M3 Abdelrahman Selim | SFP-12 (SF-008), SFP-8 (SF-004), SFP-15 (SF-011), SFP-6 (SF-002) | 5 |
| SFP-19 (SF-015) | Implement weekly availability and dated overrides | M3 Abdelrahman Selim | SFP-12 (SF-008), SFP-8 (SF-004), SFP-6 (SF-002) | 5 |
| SFP-20 (SF-016) | Implement daily detail and weekly academic calendar | M3 Abdelrahman Selim | SFP-17 (SF-013), SFP-18 (SF-014), SFP-19 (SF-015), SFP-11 (SF-007) | 3 |
| SFP-21 (SF-017) | Implement free-time and conflict validation engine | M4 Sayed Abdo | SFP-12 (SF-008), SFP-8 (SF-004), SFP-9 (SF-005) | 5 |
| SFP-22 (SF-018) | Implement hybrid scoring and deadline protection | M4 Sayed Abdo | SFP-21 (SF-017), SFP-7 (SF-003), SFP-9 (SF-005) | 5 |
| SFP-23 (SF-019) | Implement initial pure Dart rolling study plan generator | M4 Sayed Abdo | SFP-21 (SF-017), SFP-22 (SF-018), SFP-9 (SF-005) | 5 |
| SFP-24 (SF-020) | Implement English image capture and on-device OCR | M5 George Bassem | SFP-10 (SF-006), SFP-11 (SF-007), SFP-12 (SF-008) | 5 |
| SFP-25 (SF-021) | Implement Dart single-task parsing and editable review | M5 George Bassem | SFP-24 (SF-020), SFP-16 (SF-012), SFP-7 (SF-003) | 5 |
| SFP-26 (SF-022) | Implement timer controller and manual study log input seam | M5 George Bassem | SFP-12 (SF-008), SFP-10 (SF-006), SFP-11 (SF-007) | 3 |
| SFP-27 (SF-023) | Build settings and theme controls | M5 George Bassem | SFP-11 (SF-007), SFP-12 (SF-008), SFP-19 (SF-015), SFP-13 (SF-009) | 3 |

### StudyFlow Sprint 2 - Integration & Smart Features
**2026-12-10 → 2026-12-15** (inclusive, Africa/Cairo) · Jira Workstream: SFP-3 · 12 tasks · 52 SP

Goal: Complete smart plan, tracking, analytics, reminders and integrated flows

| Task | Title | Owner | Blocked by | SP |
|---|---|---|---|---:|
| SFP-28 (SF-024) | Implement atomic planner repository and proposal revision checks | M2 Abdallah ELSayed | SFP-23 (SF-019), SFP-16 (SF-012), SFP-18 (SF-014), SFP-19 (SF-015), SFP-6 (SF-002) | 5 |
| SFP-29 (SF-025) | Implement planner screens, review and session move workflow | M4 Sayed Abdo | SFP-28 (SF-024), SFP-23 (SF-019), SFP-20 (SF-016), SFP-11 (SF-007) | 5 |
| SFP-30 (SF-026) | Wire adaptive replanning triggers and regression tests | M4 Sayed Abdo | SFP-29 (SF-025), SFP-16 (SF-012), SFP-18 (SF-014), SFP-19 (SF-015), SFP-25 (SF-021), SFP-31 (SF-027) | 5 |
| SFP-31 (SF-027) | Implement idempotent study log and remaining workload transaction | M5 George Bassem | SFP-16 (SF-012), SFP-26 (SF-022), SFP-6 (SF-002) | 5 |
| SFP-32 (SF-028) | Integrate focus timer and manual logging with planned sessions | M5 George Bassem | SFP-31 (SF-027), SFP-29 (SF-025), SFP-26 (SF-022) | 3 |
| SFP-33 (SF-029) | Implement reminder preferences and Android notifications | M3 Abdelrahman Selim | SFP-18 (SF-014), SFP-19 (SF-015), SFP-20 (SF-016), SFP-27 (SF-023), SFP-28 (SF-024) | 5 |
| SFP-34 (SF-030) | Integrate missed-session and overdue notifications | M3 Abdelrahman Selim | SFP-33 (SF-029), SFP-30 (SF-026) | 3 |
| SFP-35 (SF-031) | Implement course details and progress aggregation | M4 Sayed Abdo | SFP-15 (SF-011), SFP-16 (SF-012), SFP-18 (SF-014), SFP-31 (SF-027) | 3 |
| SFP-36 (SF-032) | Implement study statistics screen and derived analytics | M2 Abdallah ELSayed | SFP-31 (SF-027), SFP-28 (SF-024), SFP-35 (SF-031) | 5 |
| SFP-37 (SF-033) | Implement reactive student dashboard and navigation shortcuts | M5 George Bassem | SFP-17 (SF-013), SFP-20 (SF-016), SFP-29 (SF-025), SFP-35 (SF-031), SFP-36 (SF-032), SFP-13 (SF-009) | 5 |
| SFP-38 (SF-034) | Integrate authentication, onboarding and all module routes | M1 Amr Heiba | SFP-14 (SF-010), SFP-17 (SF-013), SFP-20 (SF-016), SFP-25 (SF-021), SFP-29 (SF-025), SFP-32 (SF-028), SFP-33 (SF-029), SFP-36 (SF-032), SFP-37 (SF-033) | 5 |
| SFP-39 (SF-035) | Harden task/course lifecycle and Firestore validation rules | M2 Abdallah ELSayed | SFP-16 (SF-012), SFP-28 (SF-024), SFP-31 (SF-027), SFP-35 (SF-031) | 3 |

### StudyFlow Sprint 3 - QA & Release
**2026-12-16 → 2026-12-18** (inclusive, Africa/Cairo) · Jira Workstream: SFP-4 · 6 tasks · 20 SP

Goal: Regression, security, Android verification and submission-ready package

| Task | Title | Owner | Blocked by | SP |
|---|---|---|---|---:|
| SFP-40 (SF-036) | Run full scheduling regression and edge-case QA | M4 Sayed Abdo | SFP-30 (SF-026), SFP-32 (SF-028), SFP-39 (SF-035) | 3 |
| SFP-41 (SF-037) | Run real Android OCR and study tracking QA | M5 George Bassem | SFP-32 (SF-028), SFP-38 (SF-034) | 3 |
| SFP-42 (SF-038) | Run Android calendar, reminders and timezone QA | M3 Abdelrahman Selim | SFP-34 (SF-030), SFP-38 (SF-034) | 3 |
| SFP-43 (SF-039) | Verify academic flows, analytics and data-isolation tests | M2 Abdallah ELSayed | SFP-36 (SF-032), SFP-38 (SF-034), SFP-39 (SF-035) | 3 |
| SFP-44 (SF-040) | Run end-to-end acceptance and CI release gate | M1 Amr Heiba | SFP-38 (SF-034), SFP-40 (SF-036), SFP-41 (SF-037), SFP-42 (SF-038), SFP-43 (SF-039) | 5 |
| SFP-45 (SF-041) | Prepare APK, submission documentation and demo handoff | M1 Amr Heiba | SFP-44 (SF-040) | 3 |

<!-- /GEN:SPRINTS -->
