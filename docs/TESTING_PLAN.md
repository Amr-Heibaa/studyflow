# StudyFlow — Testing plan

## Quality gates (every PR, enforced by CI)
```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```
CI (`.github/workflows/ci.yml`) runs these on pushes/PRs to `main` and `develop`, and builds a debug APK once `android/` exists. Results are only "passed" if the run actually succeeded.

## Test levels
| Level | Location | Tooling | Owner / tasks |
|---|---|---|---|
| Model/contract unit tests | `test/models/` | `flutter test` | SF-003–SF-006 |
| Scheduling engine (pure Dart) | `test/planner/` | `flutter test`, injected clock | M4: SF-017–SF-019, SF-026, SF-036 |
| Image capture and OCR (S19) | `test/scanner/`, `integration_test/scanner_ocr_test.dart` | fakes in unit/widget tests; real ML Kit with generated synthetic images on a device; system camera/gallery by hand | M5: SF-020 |
| OCR parser (pure Dart) | `test/scanner/` | sample text fixtures (no images in repo unless approved) | M5: SF-021, SF-037 |
| Scan to task (S19 → S20 → repository) | `test/scanner/`, `integration_test/scan_task_emulator_test.dart` | fakes in widget tests; real ML Kit + Firebase Emulator on a device | M5: SF-021 |
| Repository/transaction tests | `test/<feature>/` | mock repos; Firebase Emulator | SF-012, SF-024, SF-027 |
| Stream cancellation | `test/core/services/repository_stream_cancellation_test.dart`, `integration_test/stream_cancellation_emulator_test.dart` | `FakeFirestore` with controllable snapshot sources; Firebase Emulator. Add every new Firestore watch method to the first file's list | SFP-46 |
| Account isolation | `test/account_isolation/`, `integration_test/account_switch_emulator_test.dart` | Two synthetic students A → B → A. Fakes hold back or fail B's reads and finish A's saves late; Firebase Emulator on a device. Add every new provider of stored data to the maps in `provider_isolation_test.dart` | SFP-48 |
| Settings and theme (S25) | `test/settings/`, `test/account_isolation/`, `integration_test/settings_emulator_test.dart` | A controllable settings repository (held, failed and late saves); Firebase Emulator on a device: fields kept, revision rule, theme after a restart and an account switch | SFP-27: SF-023 |
| Reminders and alerts (S26) | `test/notifications/`, `test/account_isolation/`, `integration_test/notifications_emulator_test.dart` | A fake phone that keeps its notifications like Android, with the app killed at every step of a logout (this proves the order of the app's steps, the device test proves what Android does); the real plugin, delivery, logout, account switch and a disabled account on a device with the Firebase Emulator. A logout that Android does not confirm, a clean-up that fails, stops halfway or ends too late, and Android 7, only with the fake phone (clean-up failures and power loss by hand on Android 15, see STATUS). Restart, force-stop, Doze and the permission dialog by hand. Missed-session and overdue alerts: rules and taps on the host, delivery and the way to a new plan on a device, a real tap by hand | SFP-33: SF-029, SFP-34: SF-030 |
| Whole app | `test/app/`, `integration_test/app_smoke_emulator_test.dart` | Host: all 27 views from the real buttons and back, in three sizes, light and dark; the auth gate while the profile is read again; one Firebase set-up. Device: a student's whole journey from `main()`, a restart and A → B → A with the Firebase Emulator. The restart is inside one process; ending the app and starting it again is checked by hand | SFP-38: SF-034 |
| Task drafts (S27) | `test/tasks/task_draft_*_test.dart`, `test/account_isolation/draft_isolation_test.dart`, `integration_test/app_smoke_emulator_test.dart` | Real SQLite on the host (`sqflite_common_ffi`), also with a file that is closed and opened again; Android's SQLite on a device | SFP-62 |
| Security rules | `test/security/` | Firebase Emulator + rules test harness | M2: SF-035, SF-039 |
| Widget tests | `test/widgets/`, `test/<feature>/` | `flutter_test`, `ProviderScope` overrides | each UI task |
| Integration / E2E | `integration_test/` | Android emulator/device + emulator backend | SF-034, SF-037, SF-038, SF-040 |
| Manual Android QA | real device | camera, notifications, timezone, lifecycle | SF-037, SF-038 |

## Scheduling engine cases
TC-01 … TC-18 and edge cases are specified in `SCHEDULING_ENGINE.md`. Each TC gets one named test (`test('TC-08 imminent deadline protection', …)`).

## Security rule cases (SF-035)
Unauthenticated read/write denied · other user's documents denied · unknown collection denied · invalid enum/type/range denied · task/course hard delete denied · owner CRUD allowed · study log duplicate ID rejected/no-op.

## Feature acceptance checks
| Area | Must verify |
|---|---|
| Auth (US-01/02) | validation, duplicate email message, safe wrong-credential message, state cleared on logout, nothing of the previous student while loading, after an error or after a retry (SFP-48) |
| Courses (US-04–06) | create/edit validation, archive hides from active + planner, restore |
| Tasks (US-07–10) | required fields, deadline date+time, soft delete, overdue derivation, search/filter |
| Calendar (US-11–13) | class conflict validation, weekly/daily views, overrides vs weekly, busy periods |
| Planner (US-15–19) | TC-01–18, proposal accept/reject, stale rejection, manual move validation, SFP-50 unit/widget/emulator: eligibility, idempotence/concurrency, revision atomicity, failure, move–pin–unpin–replan, account isolation |
| Scanner (US-20–23) | permissions/cancel, one task, missing fields left blank, temp file deleted, gallery original kept |
| Tracking (US-24–26) | timer pause/resume, log once, remaining ≥ 0, task not auto-completed |
| Notifications (US-27–29) | permission flow, schedule/update/cancel, no duplicates, missed-session prompt |
| Dashboard/Stats (US-30–32) | numbers match underlying data; empty states. Home (SFP-37): each section loads, fails and retries alone; noon, 18:00, midnight, deadline and session boundaries in the profile zone; resume; archived courses; shortcuts, Back, double tap (`test/widgets/tab_switch_taps_test.dart`); account switch (`test/dashboard/`, `test/account_isolation/`, `integration_test/dashboard_emulator_test.dart`) |
| Theme/Settings (US-33–34) | light/dark/system, preferences persisted and applied |

## Android device checks
- Camera + gallery permissions (grant, deny, "don't ask again"), process death during capture.
- Notification permission (Android 13+), reminders after reboot/app start reconciliation, approximate timing accepted.
- Device time-zone change and DST date; midnight rollover with the app open.
- Light/dark switching; font scaling.

## Evidence
Record executed results in `docs/TEST_RESULTS.md` (created by QA tasks SF-036–SF-040) and in the PR. Include command, date, device/emulator, pass/fail counts. Never fabricate.

## Definition of Done (from baseline)
Relevant requirement/AC met · UI consistent with prototype in light/dark · validation + loading/empty/error states · safe integration and data isolation · format/analyze/test pass (plus applicable emulator/integration/Android tests) · reviewed PR with Jira key and test evidence · docs updated if a contract changed.
