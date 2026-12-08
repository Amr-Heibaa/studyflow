# SF-006 — Android OCR spike and image picker check

Owner: M5 George Bassem · Jira: SFP-10 · Status: **fill in after running on a device**

Write only what you actually ran and saw. If something could not be run, write the blocker instead.

## 1. On-device OCR smoke test
Command (Android emulator or phone connected, `flutter devices` shows it):
```
flutter test integration_test/ocr_smoke_test.dart
```
What it does: draws `Assignment 2 due 15 Dec 2026` into a PNG in the app temp folder, runs ML Kit `TextRecognizer(script: latin)` on it, deletes the temp folder, and checks the text.

| Field | Result |
|---|---|
| Date run | _YYYY-MM-DD_ |
| Device / emulator | _e.g. Pixel 7 API 34 emulator / Samsung A54 Android 14_ |
| Flutter / Dart | _from `flutter --version`_ |
| Recognized text (from the `SF-006 OCR smoke result` log line) | _…_ |
| Test result | _PASSED / FAILED (paste error)_ |
| Temp folder deleted | _yes (asserted by the test) / no_ |

## 2. Real photo check (manual, optional but recommended)
Take a photo of a printed or on-screen English announcement and run it through the same recognizer (SF-020 builds the real screen; for now any quick debug run is fine).

| Field | Result |
|---|---|
| Image | _what was photographed (no real student data)_ |
| Recognized text quality | _good / partial / unusable + notes_ |

## 3. Image picker permissions and temp files
`image_picker` on Android opens the system camera app or the system photo picker through intents. Check:

- [ ] App does **not** declare `android.permission.CAMERA` in `android/app/src/main/AndroidManifest.xml` (if it does, the camera intent needs a runtime permission request)
- [ ] No `READ_EXTERNAL_STORAGE` / `READ_MEDIA_IMAGES` permission is needed for the photo picker
- [ ] Cancelling the camera or the picker returns `null` and does not crash
- [ ] The picked/captured file is a copy in the app cache; the original gallery image is not changed
- [ ] The app deletes its own temp copy after OCR (SF-020 implements this; the smoke test proves the pattern)
- [ ] No image is uploaded anywhere (no Firebase Storage, no network call)

## 4. Blockers / notes
_e.g. no physical device available — ran on emulator only; …_
