# models

Shared pure Dart models and enums, defined once (SF-003 student/course/task, SF-004 calendar/availability/settings, SF-005 planner, SF-006 study log). No Flutter or Firebase imports. Changes require coordination and a `docs/DECISIONS.md` entry. See `docs/DATABASE_DESIGN.md`.

## SF-003 contract

- `StudentProfile`, `Course` and `AcademicTask` are immutable validated domain
  models. Document IDs/UIDs are domain fields but are not duplicated in their
  serialized maps because ownership and identity come from Firestore paths.
- Enum storage values use the exact names from `DATABASE_DESIGN.md`.
- `ModelDateCodec` keeps shared models Firebase-free. The default codec reads
  and writes `DateTime`; a Firestore repository supplies an adapter whose
  encoder uses `Timestamp.fromDate` and decoder uses `Timestamp.toDate`.
- Every model normalizes instant fields to UTC. UI code converts those instants
  to the student's IANA time zone for display and calendar decisions; storage
  adapters must preserve the instant when mapping `Timestamp` values.
- A repository codec may resolve a temporarily null local `serverTimestamp`
  value before model construction. The default codec still rejects null for
  required timestamps. Optional timestamps remain nullable by schema.
- `fromMap`, `toMap` and `copyWith` are defined once here. Repositories remain
  responsible for authenticated UID scoping, timestamp adapters, atomic writes
  and surfacing storage failures.
- `toMap` emits every nullable schema field explicitly, using `null` when it is
  cleared. This prevents stale Firestore values when repositories use `update`
  or a merging `set`; repository implementations must preserve that behavior.
- `StudentRepository`, `CourseRepository` and `TaskRepository` are the shared
  persistence interfaces. Course-scoped task views filter `watchTasks()` in a
  provider rather than adding another repository method (D-026).
- `fromMap` throws `FormatException` for missing, wrongly typed or unknown
  stored values. It throws `ModelValidationException` when values have the
  correct storage type but violate domain invariants.

## SF-004 contract (calendar, availability, settings)

- `TimetableClass`, `StudyAvailability`, `AvailabilityOverride` and
  `UserSettings` follow the SF-003 conventions above (validated, `fromMap` /
  `toMap` / `copyWith`, explicit `null`, UTC `createdAt`/`updatedAt`).
- Recurring and local values are **not** instants (D-024): an ISO weekday
  (`1` = Monday … `7` = Sunday) plus minutes from local midnight in the
  student's IANA time zone, and `LocalDate` (`YYYY-MM-DD`). A `MinuteRange` is
  `[start, end)` with `0 ≤ start < end ≤ 1440` and never crosses midnight.
  Converting an instant to a local date/minute is done by the caller with the
  student's time zone, never inside these models.
- `LocalDate` and `MinuteRange` are the shared building blocks, defined only
  here. Since SF-008 the planner uses them too: `features/planner/domain/time_slot.dart`
  re-exports them and adds planner-only helpers (D-029).
- `StudyAvailability` always stores all seven weekdays; intervals are
  normalized on construction. `AvailabilityOverride.availableSlots`: `null` =
  weekly applies, `[]` = not available that day.
- `UserSettings` is the single source of truth for settings (D-029); ranges
  are D-030 (session 1–1440, break 0–1440, daily limit 1–1440). The planner's
  `StudyPreferences` is a view built with `StudyPreferences.fromSettings`. Notifications are stored as
  `{type: {enabled: bool}}`; `deadline` and `exam` also have `leadMinutes`
  (D-049).
- `ClassRepository`, `AvailabilityRepository` and `SettingsRepository` are the
  persistence interfaces. Every class/availability write, and a settings write
  that changes session, break or daily-limit minutes, bumps `inputRevision`.
  In-memory fakes: `test/models/calendar_fake_repositories.dart`.

## SF-005 / SF-006 contract (planner records, study logs)

- `StudySession` + `SessionStatus` and `PlannerState` are the planner's shared
  records (exported from `models.dart`). They are plain data for now:
  validation, UTC normalization and `fromMap`/`toMap` are added with the
  Firestore planner repository (SF-024).
- `StudyLog` follows the SF-003 conventions. Identity (D-032): session logs use
  `StudyLog.idForSession(sessionId)` = `session_<sessionId>`; a standalone log
  ID is generated once per save, reused on retry and never starts with
  `session_`. `StudyLogRepository.recordStudySession` returns `recorded` or
  `alreadyRecorded`. The transaction that makes this idempotent in Firestore is
  SF-027. In-memory fake: `test/study_tracking/fake_study_log_repository.dart`.
