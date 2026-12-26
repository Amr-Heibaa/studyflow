# integration_test

End-to-end flows on emulator/device (SF-034, SF-037, SF-038, SF-040). Use the Firebase Emulator and demo accounts only. Run: `flutter test integration_test` with a connected Android device/emulator. `ocr_smoke_test.dart` and `scanner_ocr_test.dart` use the real ML Kit recognizer and need no Firebase.

SFP-28: run `flutter test integration_test/planner_repository_emulator_test.dart`
with the local Auth/Firestore emulators started as documented in
`docs/GETTING_STARTED.md` (JDK 21). The suite creates isolated synthetic accounts,
asserts emulator mode, and verifies atomic acceptance, stale rejection, history,
workload preservation and session movement. Never point it at cloud data.
