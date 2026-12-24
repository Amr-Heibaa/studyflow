# feature: scanner

Camera/gallery, on-device English ML Kit OCR, Dart single-task parser, review (FR-07; S19-S20).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## S19 image capture and OCR (SFP-24)

**Entry point:** Tasks → "Scan task" (`TasksScreen.onScanTask`, D-038), wired in
`lib/app/shell_destinations.dart`. S19 is a pushed route; there is no route name.

| File | Role |
|---|---|
| `domain/scan_problem.dart` | `ScanProblem`: every failure with its student-facing text. `ScanFailure` is the only exception the data layer throws |
| `data/scan_image_source.dart` | `ScanImageSource`: system camera/gallery through `image_picker`; `null` = cancelled |
| `data/scan_image_store.dart` | `ScanImageStore`: opens-as-image check, size limit, deletion, sweep of leftovers, owner of an open picker |
| `data/text_recognition_service.dart` | `TextRecognitionService`: ML Kit Latin recognizer, one request at a time |
| `providers/scanner_providers.dart` | `scannerControllerProvider` (`ScannerState`), auto-disposed with the screen |
| `presentation/screens/academic_scanner_screen.dart` | S19 |

**Flow:** choose or take an image → preview → Scan announcement → text. A scan
can be cancelled. An unreadable or failed scan keeps the image, so the student
can try again, retake it or choose another one. Cancelling the camera or gallery
changes nothing and shows no error.

### Temporary images
- The app never receives the original gallery file: `image_picker` copies it to
  `<app cache>/<uuid>/`. A capture is written to `<app cache>/<uuid…>.jpg`.
- `ScanImageStore` deletes a file only when its resolved path is inside the app
  cache. Everything else is treated as the student's file and left alone.
- The image is deleted after a successful scan, on replacement and when S19
  closes. The picker also leaves an empty file behind after a cancelled capture,
  a failed choice can leave a partial copy, and a killed app leaves its image.
  These are swept after a cancel or failure, each time S19 opens and at app start
  (`scanImageCleanupProvider`, watched by `AuthGate`). The app-start cleanup waits
  until the signed-in account is known and removes only files with the picker's
  names; other cache files are left alone.
- If Android destroys the app while the camera is open, the photo is recovered
  the next time S19 opens (`retrieveLostData`). The app restarts on Home; it does
  not reopen S19 by itself. While the picker is open, the UID is kept in
  `<app cache>/scanner_picker_owner`; a photo without a matching owner is deleted
  and never shown. The app-start cleanup keeps the owner's photo for one hour after
  the picker was opened, so S19 can still recover it; later starts delete it.
- Never log the image, its path or the recognized text. After a capture
  `image_picker` asks Android's media scanner to index the file, and Android logs
  its random private name; the scan fails and nothing appears in the gallery.

### Large images
ML Kit loads the full image into memory. A 200 MP photo got the app killed on a
2 GB emulator, so `ScanImageStore.prepare` limits the size first. These are
internal safeguards, not product requirements.

- **JPEG above 4096 × 3072 (12.6 MP)** is shrunk to that many pixels, about 50 MB
  decoded. An A4 page then still has about 370 dpi, far above the 16 × 16 pixels
  per character ML Kit asks for. JPEG can be decoded at a reduced size, so the full
  image is never in memory. The result replaces the temporary copy; the decoder
  applies the EXIF rotation, so the text stays upright.
- **Other formats above 8192 × 6144 (50.3 MP)** are refused with a message.
  They must be decoded in full (about 200 MB at the limit), so shrinking them would
  need the same memory. Below the limit they are scanned as they are.
- An image that is damaged or cannot be decoded gives a message, never a crash.

### Permissions
The manifest declares no camera or storage permission, because the system camera
and photo picker need none. **Do not add `CAMERA`:** the camera intent would then
need a runtime grant. `cameraPermissionDenied` is mapped in case a future plugin
merges that permission; Android does not report "denied permanently" separately.

### Handoff to SFP-25 (S20)
Pass `onTextRecognized` where S19 is opened. It is called once per successful scan
with the trimmed text, line breaks included. By then the image is deleted and S19
is reset, so returning from S20 starts a new scan.

```dart
AcademicScannerScreen(
  onTextRecognized: (text) => Navigator.of(context).push(/* S20 with text */),
)
```

Without the callback (today) S19 shows the text itself and says that turning it
into a task is not available yet. SFP-25 must not pick images or call ML Kit
again. The text is raw OCR output: it can contain misread characters, and the
order of text blocks is ML Kit's. Parser fixtures:
`test/scanner/fixtures/ocr_announcement_fixtures.dart`.

### Tests
- `flutter test test/scanner`
- Real ML Kit, needs an Android device, no Firebase:
  `flutter test integration_test/scanner_ocr_test.dart`
- Camera, gallery, cancel and cleanup go through system apps and are checked by
  hand; evidence is in `docs/STATUS.md`.

## Jira tasks touching this folder (key — owner — title)

- SFP-10 (SF-006) — M5 George Bassem — Verify Android OCR and define study log contract
- SFP-24 (SF-020) — M5 George Bassem — Implement English image capture and on-device OCR
- SFP-25 (SF-021) — M5 George Bassem — Implement Dart single-task parsing and editable review
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
