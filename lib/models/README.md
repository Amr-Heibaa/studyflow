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
