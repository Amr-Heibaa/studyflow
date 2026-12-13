# feature: courses

Course CRUD, archive/restore, details and progress (FR-03; S06-S09).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## SFP-15 entry points

- `data/firebase_course_repository.dart`: owner-scoped Firestore stream and
  transactional add/edit/archive/restore.
- `domain/course_colors.dart`: suggested form swatches and the course colour
  input format; stored course colours remain user-chosen `#RRGGBB` values.
- `providers/course_providers.dart`: user-scoped repository, active/archived
  streams and mutation controller.
- `presentation/screens/courses_screen.dart`: S06 active list.
- `presentation/screens/add_edit_course_screen.dart`: S08 validated form.
- `presentation/screens/archived_courses_screen.dart`: S09 history/restore.

Course details and derived progress remain SFP-35 (SF-031). Tests use repository
overrides or the local Firebase Emulator; widgets never use cloud data.

## SFP-35 progress handoff (D-040)

The live Jira owner is M4 under D-S10 (the original backlog role may still show
M2). Course task progress is completed eligible tasks divided by all eligible
tasks. SFP-35 must define the eligible-task denominator and the empty-course
result explicitly. Keep that completion ratio separate from estimated workload
and from actual studied minutes, which come only from persisted
`studyLogs.actualMinutes`; never derive actual time from
`estimatedMinutes - remainingMinutes`.

Run the repository integration coverage with Firebase Auth and Firestore
emulators active:

```sh
flutter test integration_test/course_repository_emulator_test.dart -d <android-device-id>
```

## Jira tasks touching this folder (key — owner — title)

- SFP-7 (SF-003) — M2 Abdallah ELSayed — Define shared student, course and task models/contracts
- SFP-15 (SF-011) — M2 Abdallah ELSayed — Implement course repository and management screens
- SFP-35 (SF-031) — M4 Sayed Abdo — Implement course details and progress aggregation
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.

## Seam for SF-011 (added by SF-010)
`providers/course_providers.dart` declares `courseRepositoryProvider` (watches `currentUidProvider`). Its body throws until SF-011 replaces it with the Firestore implementation — keep the name and location so first-time setup (S04) uses the same repository. Setup creates courses with a caller-generated 20-character ID, `difficulty: medium`, a palette colour and no credit hours (D-P14).
