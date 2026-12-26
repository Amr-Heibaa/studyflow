# feature: statistics

Derived analytics from real logs/tasks/sessions (FR-10; S23).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Analytics handoff (D-040)

- SFP-35 (live owner M4 under D-S10; the original backlog role may show M2):
  course task progress is completed eligible tasks divided by all eligible
  tasks. **Implemented** in `domain/course_progress.dart` (`CourseProgress.of`):
  every task of the course that is not deleted is eligible; a course without
  tasks has `completion == null`, not 0 (D-050).
- SFP-36 (M2): aggregate actual studied minutes exclusively from persisted
  `studyLogs.actualMinutes`; calculate completion metrics independently from
  `status == completed`.
- Keep actual study time, estimated/remaining workload and completion metrics
  visibly distinct. Never use `estimatedMinutes - remainingMinutes` as actual
  studied time, including for manually completed tasks.

## Reusing course progress in SFP-36 and SFP-37 (D-050)

`CourseProgress` is pure Dart. Do not write a second formula:

```dart
CourseProgress.of(String courseId,
    {required Iterable<AcademicTask> tasks, required Iterable<StudyLog> logs})
```

| Field | Meaning |
|---|---|
| `completedTasks`, `totalTasks` | tasks of the course that are not deleted |
| `completion` | `completedTasks / totalTasks` (0 to 1); `null` without tasks |
| `studiedMinutes` | sum of `actualMinutes` of the logs with this `courseId` |

- **Inputs:** pass the whole lists of `tasksProvider` and `studyLogsProvider`;
  it filters by course and ignores deleted tasks. For a period, pass only the
  logs of that period. Each log is one document, so each counts once.
- **Many courses:** call it once per course. Take courses from
  `taskCoursesProvider` to include archived ones, or `coursesProvider` for
  active ones only.
- **One course:** `courseDetailsProvider(courseId)`
  (`AsyncValue<CourseDetails?>`) already has `progress`; `null` data means the
  course does not exist.
- **Empty:** show a text such as "No tasks yet" when `completion` is null, never
  0%. No logs is `studiedMinutes == 0`.
- **Loading, error, accounts (D-044):** combine the sources with
  `combineAccountData`: the first final error wins, then loading. Retry the
  `…Of` families (`retryCourseDetails` shows how) and add each new provider to
  `test/account_isolation/provider_isolation_test.dart`.
- **Tests:** `test/statistics/course_progress_test.dart`,
  `test/courses/course_details_screen_test.dart`.

## Jira tasks touching this folder (key — owner — title)

- SFP-35 (SF-031) — M4 Sayed Abdo — Implement course details and progress aggregation
- SFP-36 (SF-032) — M2 Abdallah ELSayed — Implement study statistics screen and derived analytics
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
