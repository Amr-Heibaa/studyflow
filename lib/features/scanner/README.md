# feature: scanner

Camera/gallery, on-device English ML Kit OCR, Dart single-task parser, review (FR-07; S19-S20).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## S19 image capture and OCR (SFP-24)

**Entry points:** Tasks → "Scan task" (`TasksScreen.onScanTask`, D-038) and Home →
"Scan task" (S05), both wired in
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

### Handoff to S20
`onTextRecognized` is called once per successful scan with the trimmed text, line
breaks included. By then the image is deleted and S19 is reset, so returning from
S20 starts a new scan. Without the callback S19 only shows the text.

### Tests
- `flutter test test/scanner`
- Real ML Kit, needs an Android device, no Firebase:
  `flutter test integration_test/scanner_ocr_test.dart`
- Whole scan-to-task flow, needs an Android emulator and the Auth + Firestore
  emulators: `flutter test integration_test/scan_task_emulator_test.dart`
- Camera, gallery, cancel and cleanup go through system apps and are checked by
  hand; evidence is in `docs/STATUS.md`.

## S20 parsing and review (SFP-25)

`openTaskScanner(context)` runs the whole flow: S19 → S20 → `TaskRepository.add`
→ back to the tab it was opened from (Tasks or Home). Discarding a review returns to an empty S19 and saves nothing.

| File | Role |
|---|---|
| `domain/announcement_parser.dart` | `parseAnnouncement(text, courses:)`: pure, deterministic Dart |
| `domain/deadline_parser.dart` | Date and time part of the parser |
| `domain/parsed_announcement.dart` | `ParsedAnnouncement`, `ParsedField<T>`: a value, or why there is none (`missing`, `ambiguous`, `invalid`) |
| `providers/task_review_providers.dart` | `taskReviewControllerProvider`: saves the reviewed draft once |
| `presentation/screens/extracted_task_review_screen.dart` | S20 |
| `presentation/scan_task_flow.dart` | Navigation between S19 and S20 |

**The parser never guesses.** A field that is not clear in the text stays empty
with a reason, and the student fills it in:
- a date without a year, `03/04/2027` (day or month first?), two dates, a relative
  date ("next Sunday"), a weekday that does not match its date, `l5/O1/2027`
- a time without am/pm from 1 to 12, or no time at all (never midnight or 23:59)
- a course code the student does not have, two courses, an archived course, or a
  course name inside a longer one
- estimate and priority are never read from the text

**Several tasks in one announcement:** the student picks the one to keep. S20
creates at most one task.

**Saving** goes through `TaskFormInput`, so S20 has the same validation and time
zone rules as S12 (D-037): the deadline is in the profile's IANA zone, and a time
that a clock change skips or repeats is rejected. Tasks get `source: ocr`. A past
deadline shows a hint but can be saved, as in S12.

**Exactly once:** one S20 has one task ID. When the answer to a save is lost, the
task may already exist; a retry with the same ID then counts as saved. Fields the
student edited since then are written with `TaskRepository.update`. All other
fields, the status and the remaining minutes keep their stored values, because
the task may have been changed elsewhere (D-036, D-039). When nothing differs,
nothing is written and `inputRevision` stays the same. As with an open S12 form,
a change made elsewhere between this read and the update can still be overwritten;
completion and remaining minutes are protected inside the transaction.

The recognized text lives only in memory and is gone when S20 closes or the
account changes. Never log it or store it.

## Jira tasks touching this folder (key — owner — title)

- SFP-10 (SF-006) — M5 George Bassem — Verify Android OCR and define study log contract
- SFP-24 (SF-020) — M1 Amr Heiba — Implement English image capture and on-device OCR
- SFP-25 (SF-021) — M1 Amr Heiba — Implement Dart single-task parsing and editable review
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
