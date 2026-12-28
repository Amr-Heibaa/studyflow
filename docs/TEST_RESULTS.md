# StudyFlow — Test results

Results of the QA tasks SF-036 to SF-040. Only checks that were really run are listed.

## SFP-40 (SF-036) scheduling regression — 2026-12-27

**Status: tests complete with the final rules of SFP-39 (#49, #58, #62); see the final run below.**

### First run, 2026-12-27 (rules of #49)

Code: fbaf997 on `feature/SFP-40-scheduling-regression`, merged with `develop` 1b1a0a9. Only documents changed after the run. Flutter 3.50.1, Windows 11. Device: Android 15 emulator with the local Auth and Firestore emulators.

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test integration_test` | 274 files, 0 changed |
| `flutter analyze` | No issues found |
| `flutter test` (all 76 test files, in two halves) | 1250 passed (671 + 579), 0 failed, 0 skipped |
| `flutter test -d emulator-5554 integration_test/planner_repository_emulator_test.dart` | 16 passed |
| `flutter test -d emulator-5554 integration_test/planner_screens_emulator_test.dart` | 9 passed |
| `flutter test -d emulator-5554 integration_test/study_log_repository_emulator_test.dart` | 9 passed |
| `flutter test -d emulator-5554 integration_test/account_switch_emulator_test.dart` | 2 passed |

The first attempt at one half stopped before any test ran, because both halves wrote the same build cache file. It was run again alone.

### Final run, 2026-12-28 (final rules)

Code and rules: `develop` 257578b, with SFP-59 (#58) and SFP-39 PR B (#62). Same computer and emulator.

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test integration_test` | 310 files, 0 changed |
| `flutter analyze` | No issues found |
| `flutter test` | 1516 passed, 0 failed, 0 skipped. With the test fix, on `develop` 0f72623: 1519 passed |
| `integration_test/planner_repository_emulator_test.dart` | 16 passed |
| `integration_test/planner_screens_emulator_test.dart` | 9 passed |
| `integration_test/study_log_repository_emulator_test.dart` | 13 passed |
| `integration_test/account_switch_emulator_test.dart` | 2 passed after a fix of the test; before it, 2 failed. See below |

The other suites that write to Firestore also passed with these rules: `task_repository` 10, `course_repository` 4, `settings` 9, `timetable` 3, `availability` 4, `profile` 3, `auth` 5, `statistics` 1, `course_details` 3, `dashboard` 1, `sfp41_ocr_tracking_qa` 7.

- **Account switch:** a date error in the test, not in the app or the rules. The test saves a date change for "today" in the device's zone, but student B lives in Tokyo. From 17:00 Cairo time (winter) it is already tomorrow there, so the app rightly leaves that date out of the upcoming changes and the test waits for it in vain. With the device in Tokyo time the same test passed. The test now uses the device's tomorrow, which is never over for either student; it passed 2 of 2 at 18:22 Cairo time and again in Tokyo time.
- **Device clock:** the first attempt was stopped. The emulator had started from an old snapshot with its clock in October, and the rules refused a study log that was not within five minutes of the server time (D-053), as they should. After a cold start `planner_screens` passed.

### TC-01 to TC-18: all passed

| Cases | Where |
|---|---|
| TC-01 to TC-06, TC-08 to TC-11, TC-14, TC-15, TC-17, TC-18 | `test/planner/planner_engine_test.dart` |
| TC-07, TC-13 | `test/planner/replanning_test.dart`; TC-13 also in `study_log_repository_emulator_test.dart` |
| TC-12, TC-16 | `test/planner/planner_providers_test.dart` and `planner_repository_emulator_test.dart` |

### Extra scenarios

| Scenario | Where |
|---|---|
| Minute boundaries, partial deadline, exact break before a pin | `scheduling_regression_test.dart` |
| Clock changes (Cairo and New York, forward and back) | `scheduling_regression_test.dart`, `planner_profile_time_test.dart` |
| Duplicate and concurrent study logs | `study_log_repository_emulator_test.dart` |
| No over-allocation: 1500 seeded random weeks, each planned, accepted and planned again around pinned and ongoing sessions | `scheduling_regression_test.dart` |
| No silent replacement: generate and reject write nothing, a stale plan is refused | `planner_repository_emulator_test.dart`, `replanning_test.dart` |

### Defect found and fixed

In a week when the clocks change, a plan with a session in the skipped or repeated hour was refused on Accept, and generating again gave the same plan. That hour is now busy time (D-059). Six new tests failed before the fix.

### Not covered

Not run on a physical device or against the cloud project.

## SFP-42 (SF-038) calendar, reminders and time zones — 2026-12-28

**Status: ready for review.** Code: `develop` bb9b3d6 plus this change. Flutter 3.50.1, Windows 11. Device: Android 15 emulator (Pixel 6 image without Google Play), debug build, local Auth and Firestore emulators, synthetic students only.

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed .` | 295 files, 0 changed |
| `flutter analyze` | No issues found |
| `flutter test` on `develop` bb9b3d6, before the change | 1457 passed |
| `flutter test` with the change, in two halves | 1468 passed (812 + 656), 0 failed, 0 skipped |
| `integration_test/app_smoke_emulator_test.dart` | 1 passed (all 26 views, restart, A → B → A) |
| `integration_test/notifications_emulator_test.dart` | 5 passed. Before its fix: 4 passed, 1 failed, in both runs; see "A limit in a device test" |
| the same file, only the test that had failed, started at the worst second of a minute | 1 passed; the reminder came after 187 seconds |
| `integration_test/account_switch_emulator_test.dart` | 2 passed |
| `integration_test/profile_emulator_test.dart` | 3 passed |
| `integration_test/availability_emulator_test.dart` | 4 passed |
| `integration_test/timetable_emulator_test.dart` | 3 passed |
| `integration_test/scan_task_emulator_test.dart` | 3 passed |

Each device file ran separately with `flutter test -d emulator-5554`. The last three files in the table and the checks by hand, except its last row, ran before the change of D-057; the other device files ran on the final code. The first smoke run stopped at its own check, because the student of the checks by hand was still signed in; it was repeated on a clean install.

### A limit in a device test

"Android shows a missed session and overdue tasks once…" (SFP-34) failed twice on this emulator. It waited 180 seconds for three alerts and a class reminder. The three alerts came; the class reminder had not come when the test gave up. In the second run Android's own values were recorded:

| | Due | Android's window | Result |
|---|---|---|---|
| Three alerts | 00:45:02 | 42.7 s, until 00:45:44.7 | Shown at 00:45:44.7 |
| Class reminder of the test before | 00:43:00 | 52.1 s, until 00:43:52.1 | Shown at 00:43:52.1 |
| Class reminder | 00:46:00 | 86.2 s, until 00:47:26 | The test ended at 00:47:07 |

This emulator delivered at the end of the window. The reminder is due on a full minute, so the time it needs depends on the second at which the test starts: in about the first 15 seconds of a minute it can be more than 180 seconds. The test now calculates the end of the window from the due time (75 %, D-049) and waits until then, plus 10 seconds (D-057). For most starts that is less than before. No assertion was changed.

Proof: started right after a full minute, the reminder was due at 01:15:00 and shown at 01:16:20.8, after 187 seconds of waiting. The window ended at 01:16:24.6 at the latest. The old limit would have failed here.

### Defects found and fixed

The first three were confirmed on Android before the fix. No schema, rules, permission, dependency or repository contract changed.

| Found | Effect | Fix |
|---|---|---|
| S13 did not notice midnight while it was open | After midnight Home showed Tuesday, but the calendar still marked Monday as today, also after changing tabs, and "Add class" offered Monday. Leaving the app and coming back corrected it | `calendarTodayProvider` moves on at the student's midnight |
| "Date changes" on S15 used the phone's date, read once per app process (known since SFP-20 and SFP-37) | With the phone in a zone where it is already tomorrow, today's date change was missing from the list and today could not be picked. After midnight, yesterday's change stayed until the app was started again. The set-up card on Home reads the same date | Today is the date in the student's profile zone (D-029, D-037) |
| An unknown time zone in the profile, such as `Africa/Cairoo` | S13 was only an error page; the other tabs still opened, with messages | S24 does not save such a zone (D-057). If one is already stored, S13 says that it is unknown and works again once it is corrected |
| `UTC`, which S24 accepts, was unknown to the app: the bundled zone data has no entry of that name (found in the code while fixing the row above) | Same as above, and the weekly class reminder could not be set | `TimeZoneConverter` knows `UTC`; the weekly reminder uses the same lookup |

Eleven new host tests: six in `test/calendar/calendar_screen_test.dart`, two in `test/core/time_zone_converter_test.dart`, one each in `test/notifications/plugin_local_notifications_test.dart`, `test/onboarding/setup_providers_test.dart` and `test/profile/profile_screen_test.dart`. Four of the six calendar tests failed before the fix; the other two protect what worked already. With the two rules of D-057 switched off, four of the other five failed; the fifth tests the new `isKnown`. Three existing test files now load the time zone data, as `main()` does, and two of them use a fixed UTC time; no assertion was changed.

### Checked by hand (Android 15)

For a due time or a new day the emulator's clock was moved, so these checks say nothing about the delay of a delivery.

| Check | Result |
|---|---|
| Permission refused twice | Home and all data work. S26 says that reminders are off, first with "Allow notifications", after the second refusal with "Open phone settings". A due reminder was not shown. Android was not asked a third time |
| Allowed later in Android's settings | The notice on S26 went; the next reminder was shown with the app closed |
| Real tap on a missed-session alert, app closed | Opened the Planner with "A new plan is ready"; only that alert went. The icon opened Home afterwards. A tap on the closed group opened Home (known limit) |
| Midnight with S13 open | Fixed, see above: S13 and Home moved on together |
| Phone set to Kiritimati (+14), profile in Cairo | Home, S13 and, after the fix, S15 keep the student's date |
| Phone set to Pago Pago (−11), profile in Cairo | S15 keeps the student's date; back in Cairo all 17 reminder times were the same |
| Restart, app not opened | All 17 reminders set again at the same times |
| Deep Doze (forced), app closed | A due class reminder was shown |
| Weekly class reminder, app never opened | Shown on three Sundays in a row, and set for the next one each time |
| Summer time, 30 April 2027 | The reminder of a 10:00 class stays at 09:45 local time (07:45 UTC before, 06:45 UTC after) |
| Clock moved back four months | The reminders were set again within 3 seconds of opening the app |
| Logout | No scheduled and no shown reminder left; the channel is deleted |
| `Africa/Cairoo`, then `UTC` in the profile form | `Africa/Cairoo` is refused with "Unknown time zone. Use one like Africa/Cairo."; with `UTC` S13 opens and all 20 reminders are set |

### Limits of Android

- **Approximate times:** no exact-alarm permission (D-049, SFP-52). Android gave a window of up to 1 hour to reminders set more than about an hour ahead. No maximum delay is promised.
- **Closed group:** a tap on it opens Home (D-055).
- **Two refusals:** Android then stops asking; only its settings can allow notifications.
- **Force-stop and Android 7:** see `lib/features/notifications/README.md`.
- SFP-52, SFP-55 and SFP-57 stay open; this change does not solve their limits.

### Not covered

A physical phone, manufacturer battery limits, battery saver, Android versions other than 15 for these checks, and the length of a real delay.

## SFP-41 (SF-037) OCR and study tracking — 2026-12-28

**Status: ready for review.** Code: `develop` ab27b76 (with SFP-38 and SFP-59) plus this change, which adds a test and this section only; no app code changed. Flutter 3.50.1, macOS. Device: Android 16 (API 36) emulator `sdk_gphone64_arm64` (Medium Phone API 36.1), debug build, local Auth and Firestore emulators, synthetic students only.

| Command | Result |
|---|---|
| `flutter analyze` | No issues found |
| `flutter test` | 1478 passed, 0 failed |
| `integration_test/sfp41_ocr_tracking_qa_emulator_test.dart` (new) | 7 passed |
| `dart format .` | Only the new test file was reformatted (white space), after the run |

### What the new device test checks

The real app, the real `image_picker` adapter (`ImagePickerScanImageSource`), ML Kit, the parser, S19/S20, S21 and the Firestore repositories. Only the `ImagePicker` plugin under the adapter is replaced: it hands back a generated picture in the app cache, as the system camera and gallery do, or the plugin's platform error.

| Case | Result |
|---|---|
| Camera opened and cancelled | Nothing saved; S19 stays open with no error |
| Camera access refused (`camera_access_denied`) | "Camera access is off" with the advice to use the gallery; the gallery then scans normally |
| Camera photo → review → Save tapped twice quickly | One task, source `ocr`, course CS305 from the text, deadline 20 Jan 2027 23:59 Cairo; the temporary photo is deleted. S20 says "The scanned image has been discarded" while the review is open |
| Gallery copy → review → Discard | Nothing saved; the temporary copy is deleted |
| Announcement without a deadline | "No deadline date found", the date stays "Choose date" (nothing invented), Save writes nothing |
| Picture without text | "We couldn't read this image"; no review, nothing saved |
| Timer: 1 min focus, 2 min paused, 1 min in the background, Finish confirmed twice | One timer log of 2 minutes (paused time not counted, background time counted); remaining 60 → 58 |

Two required fields are never read from the text and were entered as a student would: the estimate and the priority.

### Checked by hand (Android 16 emulator)

| Check | Result |
|---|---|
| Real system camera opened from S19, then back without a photo | Back on S19, no task |
| StudyFlow's permissions | StudyFlow asks for no camera permission: it uses the system camera app through `image_picker` (only Notifications is listed) |
| Camera permission removed from the system Camera app, camera opened from StudyFlow | StudyFlow did not crash and created no task; the gallery still worked |

### Not covered

- A physical phone and a real camera photo of a printed announcement: no Android phone was available. The emulator's camera is its virtual scene; the Mac webcam was not used.
- The real system gallery app (the device test replaces it with a cached copy, as above).
- A timer left in the background for a long time, and Android stopping the app while the camera is open (`recoverLost`).
- The app cache could not be listed after the run (the test build is removed at the end); the deletions above are asserted by the test itself.
## SFP-62 on-device task drafts with SQLite — 2026-12-28

**Status: ready for review.** Code: `develop` ab27b76 plus this change. Flutter 3.50.1, Windows 11. Device: Android 17 (API 37) emulator, Pixel 10 Pro XL, debug build, local Auth and Firestore emulators, synthetic students only.

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed .` | 307 files, 0 changed |
| `flutter analyze` | No issues found |
| `flutter test` | 1507 passed, 0 failed, 0 skipped. 29 of them are in the three draft test files |
| `flutter test integration_test/app_smoke_emulator_test.dart` | 1 passed (all 27 views, a restart, A → B → A) |
| `flutter build apk --debug` | Built |
| `flutter build apk --release` | Built (87.8 MB); not started |

### SWE410 local storage criterion (8 marks)

"Local storage with full CRUD on at least one entity." The entity is the task draft, in the SQLite table `task_drafts` (D-058).

| Operation | In the app | Code (`SqliteTaskDraftRepository`) | Automated check |
|---|---|---|---|
| Create | Tasks → Drafts → + | `add`: `INSERT` | `task_draft_repository_test.dart`, `task_draft_screens_test.dart` |
| Read | The Drafts list | `list`: `SELECT` | same |
| Update | Tap a draft, change it, Save | `update`: `UPDATE` | same |
| Delete | Bin icon, then confirm | `delete`: `DELETE` | same |
| Kept after a restart | Close and reopen the app | the file `studyflow_local.db` | closed and reopened file in `task_draft_repository_test.dart` |

### Checked by hand on Android, with the real SQLite file

| Step | Result |
|---|---|
| Tasks → Drafts, empty list | Shown |
| Save without a title | Refused: "Draft title is required." |
| Create, then edit | The list shows the new text |
| Force-stop and reopen | The draft is still there |
| Airplane mode with the app open: edit, create, delete | All three work |
| Delete | Asks first; Cancel keeps the draft |
| Log out, register student B | B sees no draft, and adds one |
| Log in as A again | A's draft is there, B's is not |
| The database file, read with SQLite on the computer | Schema version 1, the table as designed |

![Drafts on Android](evidence/SFP-62_drafts_android.png)

In pictures 5 and 6 the title reads "Read chapter Read chapter 5" because the script that typed it did not clear the field first. Dark theme: `evidence/SFP-62_drafts_dark.png`.

### Found by the independent AI review, and fixed

A separate read-only agent reviewed the change: nothing critical, high or blocking. It does not replace the human review.

| Found | Fix |
|---|---|
| Back during a save could also close the Drafts screen, or hide a failed save (medium) | Only the form closes, and the result is shown. Two new tests; the first failed before the fix |
| Older Android versions may use `-wal` and `-shm` files, which the backup rules did not name | Named |
| A very long note could make the whole list unreadable | Length limits in the form |

### Not covered

A physical phone, TalkBack, Android versions other than 17, a real Android backup, and the release APK at runtime. A signed-in student still cannot *start* the app without a connection (SFP-61), so offline use was checked with the app already open.
