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
  logs of that period.
- **Unique-log invariant:** `CourseProgress.of` does not deduplicate logs. The
  study-log repository guarantees one persisted document per log ID through
  deterministic session IDs, stable standalone IDs and an idempotent atomic
  transaction. Pass the provider's logs through without a second deduplication
  step; period/course filtering is allowed, but no second aggregation formula.
- **Historical attribution:** `StudyLog.courseId` is the course at recording
  time. Moving a task to another course never rewrites old logs; new logs use
  its current course. Task completion and workload follow the current task
  course, while studied minutes follow each log's persisted course ID, even
  after the task has moved or been deleted.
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

## S23 and Dashboard handoff (SFP-36, M1 approved 2026-12-27)

M1 allocated D-052 to SFP-36; see the approved metric definitions in
`docs/DECISIONS.md`.
D-049 is reserved for notifications; D-050 and D-051 are already recorded
by SFP-35 and SFP-30 respectively in PR #46.

- `studyStatisticsProvider((period: StatisticsPeriod.last7Days, courseId: null))`
  returns `AsyncValue<StudyStatistics>`. `null` course means all courses,
  including archived courses. Pass a course ID for a single-course scope.
  No `.future`, extra repository, or persisted aggregate is introduced.
- `completion`, `overdueRate`: current non-deleted tasks, independent of the
  activity window. Completed status counts; overdue follows D-025 (strictly
  after deadline and not completed/deleted). Overall rate is weighted by total
  eligible tasks via `CourseProgress.of`, not an average of course percentages.
- `studiedMinutes`, `dailyMinutes`, `byCourse`: unique persisted study logs
  attributed by profile-local studiedAt date and persisted courseId, including
  logs linked to moved or deleted tasks, without deduplication in analytics.
  `byCourse` uses `CourseProgress.of` with the
  current task scope and activity-window logs. Never infer actual minutes
  from task estimates, remaining work or planned duration.
- `plannedSessions`, `completedSessions`, `sessionCompletion`: persisted
  accepted non-cancelled sessions with startAt in the window; missed and future
  accepted sessions today count in the denominator. No proposals; pin and
  conflict state do not exclude sessions. Crossing midnight counts once.
- Rates with zero denominators are null, not zero. `isEmpty` means no eligible
  tasks, study minutes or accepted sessions in scope. Last 7 Days (default)
  and Last 30 Days use inclusive local midnight start and exclusive tomorrow
  boundary with D-035/D-037; DST days are not assumed to be 24 hours.
- D-044: derived provider combines current-account facades; retry calls
  `retryStudyStatistics(ref)` to invalidate the owner-keyed source families.
  `statisticsNowProvider` shares one event-driven clock while observed: it
  schedules the next profile-local midnight or the next eligible task
  deadline (strictly after the deadline under D-025), and reschedules on
  task, profile-zone or account changes. No per-second polling. On application
  resume invalidate it (S23 already does so).
- SFP-37 reuses this exact provider on Home (D-054). `StatisticsPeriod.today`
  is only for Home's Today card; the S23 filter does not offer it. SFP-38 owns route integration; use `StatisticsScreen()`
  inside the account-keyed MaterialApp. No navigation changes in SFP-36.
