# feature: courses

Course CRUD, archive/restore, details and progress (FR-03; S06-S09).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## SFP-15 entry points

- `data/firebase_course_repository.dart`: owner-scoped Firestore stream and
  transactional add/edit/archive/restore. Cancelling `watchCourses` cancels its
  Firestore listener at once; its first error ends the stream (SFP-46).
- `domain/course_colors.dart`: suggested form swatches and the course colour
  input format; stored course colours remain user-chosen `#RRGGBB` values.
- `providers/course_providers.dart`: user-scoped repository, active/archived
  lists and mutation controller. One account's streams are `coursesOf` and
  `allCoursesOf`; invalidate those to retry (SFP-48).
- `presentation/screens/courses_screen.dart`: S06 active list.
- `presentation/screens/add_edit_course_screen.dart`: S08 validated form.
- `presentation/screens/archived_courses_screen.dart`: S09 history/restore.

- `presentation/screens/course_details_screen.dart`: S07 (SFP-35), opened from
  S06 and S09. Shows the course, its progress, classes and tasks, and links to
  S08, S11, S12 and S14. An archived course has no edit or add actions here; its
  tasks still open in S11.
- `providers/course_details_provider.dart`: `courseDetailsProvider(courseId)`
  combines the account's courses, tasks, classes and logs; retry with
  `retryCourseDetails`.

Tests use repository
overrides or the local Firebase Emulator; widgets never use cloud data.

## SFP-35 progress handoff (D-040)

The live Jira owner is M4 under D-S10 (the original backlog role may still show
M2). Course task progress is completed eligible tasks divided by all eligible
tasks. Eligible means every task of the course that is not deleted; a course
without tasks has no percentage, not 0% (D-050,
`lib/features/statistics/domain/course_progress.dart`). Keep that completion
ratio separate from estimated workload and from actual studied minutes, which
come only from persisted `studyLogs.actualMinutes`; never derive actual time
from `estimatedMinutes - remainingMinutes`.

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

## Used by first-time setup (SF-010)
First-time setup (S04) adds courses through the same `courseRepositoryProvider`, building each with `CourseFormInput` (`difficulty: medium`, no credit hours, the next `courseColorOptions` swatch) and an ID from `courseIdGeneratorProvider` (D-P14).
