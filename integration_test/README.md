# integration_test

End-to-end flows on emulator/device (SF-034, SF-037, SF-038, SF-040). Use the Firebase Emulator and demo accounts only. Run: `flutter test integration_test` with a connected Android device/emulator. `ocr_smoke_test.dart` and `scanner_ocr_test.dart` use the real ML Kit recognizer and need no Firebase.

Run the files one at a time: they share the device and the sign-in.

SFP-38: `flutter test integration_test/app_smoke_emulator_test.dart` starts the app with its
real `main()` and follows one student through all 27 views: registration, set-up, course,
class, study time, task, plan, focus timer, manual log, statistics, settings, restart,
scan, logout, a wrong password, a second student and back to the first. It also adds, edits
and deletes drafts in the real SQLite file, and checks that the second student sees none (SFP-62). Only the photo picker is replaced; the text
recognition is real. About 4 minutes, with the Auth and Firestore emulators. Allow
notifications first (`adb` command in `notifications_emulator_test.dart`), or Android's question covers
the app. `demo_fixtures_emulator_test.dart` checks the synthetic students in
`support/`; how to keep one for a demo: `docs/INTEGRATION_HANDOFF.md`.

SFP-28: run `flutter test integration_test/planner_repository_emulator_test.dart`
with the local Auth/Firestore emulators started as documented in
`docs/GETTING_STARTED.md` (JDK 21). The suite creates isolated synthetic accounts,
asserts emulator mode, and verifies atomic acceptance, stale rejection, history,
workload preservation and session movement. SFP-50 adds owner-scoped unpin eligibility, idempotence, duplicate transactions, failed reads, stale proposals, preservation of session fields and the move–pin–unpin–replan flow. Never point it at cloud data.

SFP-29, SFP-30: run `flutter test integration_test/planner_screens_emulator_test.dart` the
same way. It drives the planner screens in the real app: generate and accept,
late accept, a session that starts during the review, stale plans, Back while
saving, account switching, and no writes when accepting fails. SFP-50 also exercises move, accept with a retained pin, Unpin in S18, and a subsequent accepted replan.

SFP-28 v6 / SFP-48 (D-044): also run `flutter test integration_test/account_switch_emulator_test.dart`
with the same emulator configuration to verify the merged account-isolation app
flows. Planner-specific account switching, loading, errors, retries and delayed
operations are covered by `test/account_isolation/` and `test/planner/planner_providers_test.dart`.

SFP-35: `flutter test integration_test/course_details_emulator_test.dart` opens the
course details page (S07) in the real app: empty course, 0%, 50% and 100%, the
same study log twice, task deletion, archived history, no progress field on the
course or student, and an account switch.

SFP-27: `flutter test integration_test/settings_emulator_test.dart` checks settings
edits, the theme after a restart and an account switch, with the same emulators.

SFP-33: `flutter test integration_test/notifications_emulator_test.dart` checks lead
times on real Firestore, that Android refuses a due reminder of an account that is
not signed in, then waits for Android to deliver a reminder and checks
logout, an account switch and a disabled account. SFP-34: it also waits for the alerts of a missed session and
overdue tasks, reports a tap as the plugin does and checks that only the tapped one goes, accepts the new plan and checks that they go. It needs the same emulators and about 6 minutes.
Allow notifications when Android asks, or use the `adb` command at the top of the file.

SFP-37: `flutter test integration_test/dashboard_emulator_test.dart` runs Home (S05)
in the real app with the same emulators: a new account, live course, class,
availability, task, plan and study-log changes, a deadline that passes while Home is
open, the main shortcuts with Android Back, archiving, and an A/B/A account switch.

SFP-36: `flutter test integration_test/statistics_emulator_test.dart` uses the
same local Auth/Firestore emulators. It renders S23 using real repositories,
checks persisted session/log totals, historical log attribution, reactive log
updates, repository idempotency, attribution after a task moves between courses,
and A/B/A account switching. Study logs are recorded through the actual
atomic study-log repository, not direct document writes. Never use cloud accounts. See the
statistics feature README for the SFP-37 public provider contract.

SFP-39 PR B: deliberately missing plannerState and historical session fixtures
now use support/emulator_fixture_batch.dart solely for test setup/cleanup.
The helper only accepts local emulator hosts and the signed-in fixture
student's path. Application operations still use the real repositories and
ordinary client rules. The scanner concurrent-progress fixture now records
a real log with its atomic revision, rather than directly reducing workload.
Run the affected Android suites again with the actual hardened rules and
repeat after SFP-59 integration. Do not run these tests against production.

The exact revision fence can reject a stale concurrent commit before the Android
plugin retries it. The planner retries a commit denial at most once, only after
a new owner-scoped transaction read confirms a changed revision. The original
operation is revalidated; unchanged revisions and actual authorization failures
remain denied. Verify duplicate unpins, concurrent acceptance and conflicting
moves against the real emulator rules.

The same commit-denial contention surfaced when two distinct study logs update
one task. The study-log repository uses a bounded retry after a fresh owner
revision read, rereading log identity and latest workload. PR C (#58) is now merged into develop; the combined implementation preserves
D-053 transaction binding, log eligibility and lastStudyLogId. Re-run both
concurrency suites against the combined rules.

Physical-device test compatibility: named scanner Firebase clients use the
resolved emulator host (no automatic Android host remapping). The D-054
Dashboard physical-device timing adjustment is excluded from PR B; the strict
baseline assertion remains unchanged. A slow tablet missed the 300 ms live
window in the v2 probe; repeat on a sufficiently responsive device. The
existing deterministic gesture tests provide separate coverage.
