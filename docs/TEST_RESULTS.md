# StudyFlow — Test results

Results of the QA tasks SF-036 to SF-040. Only checks that were really run are listed.

## SFP-40 (SF-036) scheduling regression — 2026-12-27

**Status: not closed.** SFP-39 (SF-035, Firestore rules) is a blocker and is not merged. The Firebase suites below ran with the current rules and must run again after it.

Code: branch `feature/SFP-40-scheduling-regression` on `develop` 525e7e2 (uncommitted at the time of the run). Flutter 3.50.1, Windows 11. Device: Android 15 emulator with the local Auth and Firestore emulators.

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test integration_test` | 254 files, 0 changed |
| `flutter analyze` | No issues found |
| `flutter test` | 1088 passed, 0 failed, 0 skipped |
| `flutter test -d emulator-5554 integration_test/planner_repository_emulator_test.dart` | 16 passed |
| `flutter test -d emulator-5554 integration_test/planner_screens_emulator_test.dart` | 9 passed |
| `flutter test -d emulator-5554 integration_test/study_log_repository_emulator_test.dart` | 9 passed |
| `flutter test -d emulator-5554 integration_test/account_switch_emulator_test.dart` | 2 passed |

An unused import was removed from the new test file after the full run; analyze, format and `test/planner` were run again after it.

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

In a week when the clocks change, a plan with a session in the skipped or repeated hour was refused on Accept, and generating again gave the same plan. That hour is now busy time (D-P20, needs M1 approval). Six new tests failed before the fix.

### Not covered

Not run on a physical device or against the cloud project.
