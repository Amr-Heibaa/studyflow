# StudyFlow — Requirements & traceability

Source: `docs/PROJECT_SPEC.md` (baseline V1.0) and `docs/USER_STORIES.md`. This file restates requirements for quick lookup; on any difference the spec wins and the difference must be reported.

## Product scope
StudyFlow is an Android Flutter app for university students: **student organizer + adaptive study planner + academic scanner**. Tagline: *Plan smarter. Study better.* Internal completion 18 Dec 2026; submission window 19–22 Dec 2026.

### In scope (confirmed)
- Firebase email/password auth, per-user data isolation, new accounts start empty, single active semester with archived history, skippable onboarding.
- Weekly timetable + calendar (daily detail and weekly view), weekly availability, dated overrides and personal busy periods; **rolling 7 calendar days starting today**.
- Student-entered task duration; hybrid priority (urgency, student priority, course difficulty, workload); student confirms revised plans; validated manual moves; infeasibility warnings.
- English single-task OCR: camera/gallery → on-device ML Kit → deterministic Dart parser → editable review → explicit confirmation → save. No stored images; no invented deadline.
- Focus timer and manual logging; study-session completion separate from task completion; statistics from real data; local notifications; Material 3 light/dark; Android first.

### Out of scope (do not build)
Generic chatbot · Arabic OCR · multiple tasks per scan · permanent image storage · university portal integration · AI quiz/summary generator · GPA · social features · gamification · multiple active semesters · behaviour prediction · iOS-specific testing · paid AI service / custom backend.

## Functional requirements
| ID | Module | Requirement | Screens |
|---|---|---|---|
| FR-01 | Auth & profile | Register, login, logout, profile, per-user isolation | S01–S04, S24 |
| FR-02 | Dashboard | Today classes, deadlines, overdue, planned study, daily/weekly progress; quick add/scan/plan; statistics/profile access | S05 |
| FR-03 | Courses | Add/edit/view; name, code, instructor, optional credit hours, colour, difficulty; archive/restore; related tasks/classes/progress; single active semester | S06–S09 |
| FR-04 | Tasks | CRUD with soft delete; filter/search; course, type, deadline date **and time**, student priority, estimated and remaining minutes, status, description, OCR/manual source; derived overdue | S10–S12 |
| FR-05 | Timetable & calendar | Recurring lecture/tutorial/lab; daily and weekly views; deadlines, sessions, busy periods, availability overrides; conflict validation | S13–S15 |
| FR-06 | Planner | Pure Dart rolling 7-day schedule; split work; hybrid scoring + deadline protection; respect all constraints; shortage warnings; edit and revalidate pinned sessions; review/accept/reject proposals | S15–S18 |
| FR-07 | Scanner | Camera/gallery, English ML Kit, parse one task, invalid input handling, editable review, explicit confirmation, no retained image | S19–S20 |
| FR-08 | Notifications | Local reminders (assignment/exam/class/session); overdue/missed when detected; preferences; update/cancel on change; permissions | S26 + related |
| FR-09 | Study tracking | Focus timer start/pause/resume/finish; manual log; record actual minutes exactly once; update remaining work; propose reschedule | S18, S21–S22 |
| FR-10 | Statistics | Completion rate, completed/overdue counts, study by day/course, planned vs completed, course progress | S23 |
| FR-11 | Settings | Weekly availability/preferences, session/break length, daily limit, notification preferences, light/dark/system | S15, S25–S26 |

## Non-functional requirements
| ID | Requirement |
|---|---|
| NFR-01 Security | All reads/writes authenticated and owner-scoped under `/users/{uid}`; deny unknown paths; validate fields/types/enums; never test-mode rules; no secrets in Git/Jira. |
| NFR-02 Integrity | Atomic writes bump `inputRevision`; idempotent study logs; `remainingMinutes >= 0`; stale proposals rejected; uncommitted writes never reported as success. |
| NFR-03 Determinism | Scheduling engine is pure Dart with injected `now` and time zone; same input ⇒ same output; regression tests TC-01–TC-18. |
| NFR-04 Time correctness | Real device time + student IANA time zone; minute-level boundaries, day rollover and DST edges tested. |
| NFR-05 Privacy | No image upload or storage; app-created temp files deleted; gallery originals never deleted; demo data labelled. |
| NFR-06 UX quality | Material 3, approved palette, Inter, light/dark, accessible contrast, loading/empty/error/permission states, consistent sizes. |
| NFR-07 Platform | Android first; notification timing approximate (no exact-delivery promise); reconcile on app start/boot where supported. |
| NFR-08 Quality gates | `dart format`, `flutter analyze`, `flutter test` green in CI; reviewed PR with Jira key and test evidence. |
| NFR-09 Maintainability | Feature-first MVVM/Repository, contracts defined once and documented, mock-repository seams. |

## Traceability: user story → Jira tasks
<!-- GEN:TRACE -->
| Story | Tasks |
|---|---|
| US-01 | SFP-13 (SF-009), SFP-38 (SF-034) |
| US-02 | SFP-13 (SF-009), SFP-38 (SF-034) |
| US-03 | SFP-14 (SF-010), SFP-38 (SF-034) |
| US-04 | SFP-15 (SF-011), SFP-39 (SF-035) |
| US-05 | SFP-35 (SF-031) |
| US-06 | SFP-15 (SF-011), SFP-39 (SF-035) |
| US-07 | SFP-16 (SF-012), SFP-17 (SF-013), SFP-39 (SF-035) |
| US-08 | SFP-16 (SF-012), SFP-17 (SF-013), SFP-39 (SF-035) |
| US-09 | SFP-16 (SF-012), SFP-17 (SF-013), SFP-39 (SF-035) |
| US-10 | SFP-17 (SF-013) |
| US-11 | SFP-18 (SF-014) |
| US-12 | SFP-20 (SF-016) |
| US-13 | SFP-19 (SF-015) |
| US-14 | SFP-19 (SF-015) |
| US-15 | SFP-21 (SF-017), SFP-23 (SF-019), SFP-29 (SF-025) |
| US-16 | SFP-22 (SF-018) |
| US-17 | SFP-22 (SF-018), SFP-23 (SF-019), SFP-29 (SF-025) |
| US-18 | SFP-28 (SF-024), SFP-29 (SF-025), SFP-30 (SF-026) |
| US-19 | SFP-21 (SF-017), SFP-29 (SF-025), SFP-30 (SF-026) |
| US-20 | SFP-24 (SF-020) |
| US-21 | SFP-24 (SF-020), SFP-25 (SF-021) |
| US-22 | SFP-25 (SF-021) |
| US-23 | SFP-24 (SF-020), SFP-25 (SF-021) |
| US-24 | SFP-26 (SF-022), SFP-32 (SF-028) |
| US-25 | SFP-26 (SF-022), SFP-31 (SF-027), SFP-32 (SF-028) |
| US-26 | SFP-31 (SF-027), SFP-32 (SF-028) |
| US-27 | SFP-33 (SF-029) |
| US-28 | SFP-33 (SF-029) |
| US-29 | SFP-34 (SF-030) |
| US-30 | SFP-37 (SF-033), SFP-38 (SF-034) |
| US-31 | SFP-35 (SF-031), SFP-36 (SF-032) |
| US-32 | SFP-36 (SF-032) |
| US-33 | SFP-27 (SF-023), SFP-38 (SF-034) |
| US-34 | SFP-27 (SF-023), SFP-38 (SF-034) |

Foundation / QA / delivery tasks without a direct story: SFP-5 (SF-001), SFP-6 (SF-002), SFP-7 (SF-003), SFP-8 (SF-004), SFP-9 (SF-005), SFP-10 (SF-006), SFP-11 (SF-007), SFP-12 (SF-008), SFP-40 (SF-036), SFP-41 (SF-037), SFP-42 (SF-038), SFP-43 (SF-039), SFP-44 (SF-040), SFP-45 (SF-041).
<!-- /GEN:TRACE -->
