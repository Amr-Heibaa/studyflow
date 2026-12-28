# StudyFlow — Integration and QA handoff (SFP-38 / SF-034)

What the integrated app does, how it was checked, and what the four QA tasks start
from. Results and limits: `docs/STATUS.md`, section SFP-38.

## The 27 views
"Verified" means that both of these opened the view from its real button in the real
app and left it again:
- **Host:** `test/app/route_reachability_test.dart`, light and dark, 412×915; 360×640 with
  text 130%; 320×568 with text 200%. It fails on any layout overflow. Data and platform
  services are fakes.
- **Android:** `integration_test/app_smoke_emulator_test.dart`, starting at `main()`, with the
  local Auth and Firestore emulators.

It covers one way into each view. Most other ways in are covered by the tests
of the features. The data each view needs comes from its own providers; no view needs another
view to be opened first.

| ID | View | Widget | Entry points | Session state | Arguments | Leaving | Status |
|---|---|---|---|---|---|---|---|
| S01 | Splash | [`SplashScreen`](../lib/app/auth_gate.dart) | App start, until the account and its set-up are known | unknown | none | none | Verified |
| S02 | Login | [`AuthFlowScreen`](../lib/features/auth/presentation/screens/auth_flow_screen.dart) | S01 when signed out; after a logout | signed out | none | Back leaves the app | Verified |
| S03 | Register | [`AuthFlowScreen`](../lib/features/auth/presentation/screens/auth_flow_screen.dart) | S02 "Create an account" | signed out | none | Back to S02 | Verified |
| S04 | First-Time Setup | [`FirstTimeSetupScreen`](../lib/features/onboarding/presentation/screens/first_time_setup_screen.dart) | After S03, or at the next start if not finished | signed in, set-up not done | none | Finish or Skip to S05 | Verified |
| S05 | Home | [`DashboardScreen`](../lib/features/dashboard/presentation/screens/dashboard_screen.dart) | Home tab | signed in, set-up done | none | Back leaves the app | Verified |
| S06 | Courses | [`CoursesScreen`](../lib/features/courses/presentation/screens/courses_screen.dart) | Courses tab | signed in, set-up done | none | Back to Home | Verified |
| S07 | Course Details | [`CourseDetailsScreen`](../lib/features/courses/presentation/screens/course_details_screen.dart) | A course on S06 or S09 | signed in, set-up done | course id | Back | Verified |
| S08 | Add/Edit Course | [`AddEditCourseScreen`](../lib/features/courses/presentation/screens/add_edit_course_screen.dart) | S06 add, S07 edit, S05 set-up card | signed in, set-up done | course (edit) | Save, Cancel or Back | Verified |
| S09 | Archived Courses | [`ArchivedCoursesScreen`](../lib/features/courses/presentation/screens/archived_courses_screen.dart) | S06 "Archived courses" | signed in, set-up done | none | Back | Verified |
| S10 | Tasks | [`TasksScreen`](../lib/features/tasks/presentation/screens/tasks_screen.dart) | Tasks tab | signed in, set-up done | none | Back to Home | Verified |
| S11 | Task Details | [`TaskDetailsScreen`](../lib/features/tasks/presentation/screens/task_details_screen.dart) | A task on S10, S05, S07 or S13 | signed in, set-up done | task id, time zone | Back | Verified |
| S12 | Add/Edit Task | [`AddEditTaskScreen`](../lib/features/tasks/presentation/screens/add_edit_task_screen.dart) | S10, S05 and S07 add, S11 edit | signed in, set-up done | time zone, task (edit) | Save or Back | Verified |
| S13 | Calendar | [`CalendarScreen`](../lib/features/calendar/presentation/screens/calendar_screen.dart) | Calendar tab | signed in, set-up done | none | Back to Home | Verified |
| S14 | Add/Edit Class | [`ClassFormScreen`](../lib/features/calendar/presentation/screens/class_form_screen.dart) | S13 and its Timetable list, S07, S05 set-up card | signed in, set-up done | class or course (optional) | Save, Cancel or Back; asks before unsaved changes are lost | Verified |
| S15 | Study Availability | [`StudyAvailabilityScreen`](../lib/features/calendar/presentation/screens/study_availability_screen.dart) | S13, S16, S25, S05 set-up card | signed in, set-up done | none | Back; asks before unsaved changes are lost | Verified |
| S16 | Study Planner | [`PlannerScreen`](../lib/features/planner/presentation/screens/planner_screen.dart) | Planner tab | signed in, set-up done | none | Back to Home | Verified |
| S17 | Plan Review | [`PlanReviewScreen`](../lib/features/planner/presentation/screens/plan_review_screen.dart) | S16 Generate or "Review new plan"; S18 when a pinned session moves | signed in, set-up done | none | Accept, Reject or Back | Verified |
| S18 | Session Details | [`SessionDetailsScreen`](../lib/features/planner/presentation/screens/session_details_screen.dart) | A session on S16, S13 or S05 | signed in, set-up done | session | Back; closes when the session changes | Verified |
| S19 | Academic Scanner | [`AcademicScannerScreen`](../lib/features/scanner/presentation/screens/academic_scanner_screen.dart) | "Scan task" on S10 and S05 | signed in, set-up done | none | Back | Verified |
| S20 | Extracted Task Review | [`ExtractedTaskReviewScreen`](../lib/features/scanner/presentation/screens/extracted_task_review_screen.dart) | S19 after a scan | signed in, set-up done | scan result | Save to the first screen; Discard to S19 | Verified |
| S21 | Focus Timer | [`FocusTimerScreen`](../lib/features/study_tracking/presentation/screens/focus_timer_screen.dart) | S18 "Start focus timer" | signed in, set-up done | task, course and session | Finish or Back; asks if time would be lost | Verified |
| S22 | Manual Study Log | [`ManualStudyLogScreen`](../lib/features/study_tracking/presentation/screens/manual_study_log_screen.dart) | S18 "Log time manually", S11 "Log study time" | signed in, set-up done | task, course and session (all optional) | Save, Cancel or Back | Verified |
| S23 | Statistics | [`StatisticsScreen`](../lib/features/statistics/presentation/screens/statistics_screen.dart) | S05 | signed in, set-up done | none | Back | Verified |
| S24 | Profile | [`ProfileScreen`](../lib/features/profile/presentation/screens/profile_screen.dart) | Avatar on S05, S10, S13 and S16 | signed in, set-up done | none | Back; Log out to S02 | Verified |
| S25 | Settings | [`SettingsScreen`](../lib/features/settings/presentation/screens/settings_screen.dart) | S24 | signed in, set-up done | none | Back; Log out to S02 | Verified |
| S26 | Notification Preferences | [`NotificationPreferencesScreen`](../lib/features/notifications/presentation/screens/notification_preferences_screen.dart) | S25 | signed in, set-up done | none | Back | Verified |
| S27 | Drafts (SFP-62) | [`TaskDraftsScreen`](../lib/features/tasks/presentation/screens/task_drafts_screen.dart), form [`TaskDraftFormScreen`](../lib/features/tasks/presentation/screens/task_draft_form_screen.dart) | S10 "Drafts" | signed in, set-up done | none; draft (edit) | Back; the form also on Save | Verified |

## Demo students
`integration_test/support/demo_fixtures.dart` creates a complete synthetic student through
the real repositories. It is test code: `lib/` cannot import it, nothing calls it at startup,
and it refuses any backend but the local emulators. Every run uses new addresses
(`…@example.test`), and its cleanup removes only the student it made. The rules do not let
a client delete the profile document, so the synthetic name stays until the emulators stop.

```
flutter test integration_test/demo_fixtures_emulator_test.dart
flutter test integration_test/demo_fixtures_emulator_test.dart --dart-define=KEEP_DEMO_STUDENT=true
```

The second command keeps the student and prints `DEMO_STUDENT <address>`; the password is
`demoPassword` in the fixture file. A device test installs a test build, so run
`flutter run` afterwards and log in.

## Before any QA task
1. Start the local emulators and an Android emulator (`docs/GETTING_STARTED.md`, section 5).
2. Run the device tests one file at a time, and the smoke test first.
3. Allow notifications: `adb shell pm grant edu.miu.studyflow android.permission.POST_NOTIFICATIONS`.
4. Use synthetic accounts only. A release build uses the cloud project; do not test with it.
5. Record results in `docs/TEST_RESULTS.md`.

## SFP-41 (SF-037) OCR and study tracking — M5 George Bassem
- **Ready:** scanner from Tasks and Home, review, save as one task; timer and manual log from S18, manual log from S11.
- **Checked here:** scan with a generated picture and the real ML Kit, discard and save; exactly one task; a 1-minute timer run and a 30-minute manual log, 31 minutes in Statistics and on Home.
- **To do:** the real camera and gallery, denied permission, unreadable pictures and missing deadlines; timer pause, resume, background and double finish by hand; image cleanup.
- **Know before:** SFP-58 (flaky scanner test) and SFP-59 (study-log rules) are open. A manual log saved while offline can finish later than the screen shows.

## SFP-42 (SF-038) calendar, reminders and time zones — M3 Abdelrahman Selim
- **Ready:** calendar with classes, deadlines and sessions; timetable, availability and date changes; notification preferences; reminders follow the signed-in student.
- **Checked here:** a class is added and shown on S07; study times are stored; the plan covers the whole task; a switch on S26 is stored; `notifications_emulator_test.dart` for delivery, logout and account switch.
- **To do:** denied notification permission by hand, day rollover with the app open, changed device time zone, restart, Doze, a real tap on a reminder.
- **Know before:** SFP-52, SFP-55 and SFP-57. For a new account, reminders now start after the account's set-up documents exist (SFP-38).

## SFP-43 (SF-039) academic flows, analytics, isolation — M2 Abdallah ELSayed
- **Ready:** courses, tasks, progress and statistics on one data source; the demo student has an archived course, a completed task, two logs and an accepted plan.
- **Checked here:** A → B → A on the device, with a check of every frame for A's data while B is signed in, and refused reads of A's documents as B; the same on the host while B's reads wait or fail.
- **To do:** the acceptance cases of SFP-43 for filters, overdue, archive and restore, and statistics against prepared logs; the rules tests again once SFP-39's stricter rules (parts B and C) and SFP-59 are merged.
- **Know before:** a session whose task moved to another course can be logged; the log belongs to the task's course now.

## SFP-44 (SF-040) end-to-end acceptance and release gate — M1 Amr Heiba
- **Ready:** `app_smoke_emulator_test.dart` covers register → course → task and scan → plan → review → study → statistics → logout.
- **To do:** repeat it on the release candidate, check a physical phone, light and dark by hand, and collect the results of SFP-41 to SFP-43.
- **Blocked by:** SFP-41, SFP-42 and SFP-43.
- **Decide before the release:** the release APK is signed with the debug key (SF-041), its behaviour at runtime was never checked, and a signed-in student cannot start the app offline.
