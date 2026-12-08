# SF-006 — Android OCR spike and image picker check

Owner: M5 George Bassem · Jira: SFP-10 · Status: **on-device OCR smoke test PASSED (2026-12-08)**

Write only what you actually ran and saw. If something could not be run, write the blocker instead.

## 1. On-device OCR smoke test
Command (Android emulator or phone connected, `flutter devices` shows it):
```
flutter test integration_test/ocr_smoke_test.dart
```
What it does: draws `Assignment 2 due 15 Dec 2026` into a PNG in the app temp folder, runs ML Kit `TextRecognizer(script: latin)` on it, deletes the temp folder, and checks the text.

| Field | Result |
|---|---|
| Date run | 2026-12-08 |
| Device / emulator | Android emulator `Medium_Phone_API_36.1` (sdk gphone64 arm64, Android 16 / API 36), host macOS 26.6.2 arm64 |
| Flutter / Dart | Flutter 3.50.1 stable / Dart 3.14.0; JDK 17 (Temurin) for Gradle |
| Recognized text (from the `SF-006 OCR smoke result` log line) | `Assignment 2 due 15 Dec 2026` (exact match) |
| Test result | PASSED: `+1: All tests passed!` (first Gradle build ≈ 20 min) |
| Temp folder deleted | yes (asserted by the test) |

## 2. Real photo check (manual, optional but recommended)
Take a photo of a printed or on-screen English announcement and run it through the same recognizer (SF-020 builds the real screen; for now any quick debug run is fine).

| Field | Result |
|---|---|
| Image | not run yet; covered by SF-020 / SF-037 |
| Recognized text quality | n/a |

## 3. Image picker permissions and temp files
`image_picker` on Android opens the system camera app or the system photo picker through intents. Check:

- [x] App does **not** declare `android.permission.CAMERA` in `android/app/src/main/AndroidManifest.xml` (if it does, the camera intent needs a runtime permission request)
- [ ] No `READ_EXTERNAL_STORAGE` / `READ_MEDIA_IMAGES` permission is needed for the photo picker
- [ ] Cancelling the camera or the picker returns `null` and does not crash
- [ ] The picked/captured file is a copy in the app cache; the original gallery image is not changed
- [ ] The app deletes its own temp copy after OCR (SF-020 implements this; the smoke test proves the pattern)
- [x] No image is uploaded anywhere (no Firebase Storage, no network call): ML Kit runs on-device; no storage dependency added

## 4. Blockers / notes
- Ran on an emulator only; no physical phone test yet (planned in SF-037).
- Picker cancel, gallery-copy and temp-file cleanup in the real flow are implemented and verified in SF-020; this spike proves the recognizer and the delete-after-OCR pattern.
- Packages resolved: `google_mlkit_text_recognition ^1.0.3`, `image_picker ^1.2.4`, dev `integration_test` (SDK).
