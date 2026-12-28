# StudyFlow — Database design (Cloud Firestore, proposed V1.0)

Status: **proposed schema from the approved baseline**. Firebase project `studyflow-miu` and baseline owner-only rules exist (SF-002, D-012, D-021); the schema itself is not implemented yet. Contract changes need team agreement and a `docs/DECISIONS.md` entry. Owners: shared models SF-003 (M2), SF-004 (M3), SF-005 (M4), SF-006 (M5); review SF-008 (M1); rules hardening SF-035 (M2).

## Ownership model
Everything lives under the authenticated user's document. No owner UID is duplicated inside subcollection documents; ownership is the path.

```
users/{uid}
  courses/{courseId}
  tasks/{taskId}
  classes/{classId}
  availability/weekly
  availabilityOverrides/{YYYY-MM-DD}
  studySessions/{sessionId}
  studyLogs/{logId}
  settings/main
  plannerState/current
```

Actual instants use UTC `DateTime` in shared models and Firestore timestamps in
repositories (D-024). Weekly recurring schedules and local availability retain
their local calendar representation.
Nullable model fields are serialized explicitly as `null` when absent or
cleared so partial/merging repository writes cannot retain stale values.

## Documents and fields
### `users/{uid}`
| Field | Type | Notes |
|---|---|---|
| fullName | string | required |
| email | string | mirrors Auth email; passwords are never stored |
| university | string? | optional |
| timeZone | string | IANA, e.g. `Africa/Cairo`; S24 saves only zones the app can convert (D-057) |
| onboardingCompleted | bool | false at registration; skip sets true without data |
| createdAt, updatedAt | timestamp | |

### `courses/{courseId}`
| Field | Type | Notes |
|---|---|---|
| name | string | required |
| code | string? | real course metadata only; never demo codes |
| instructor | string? | |
| creditHours | int? | optional, > 0 |
| difficulty | enum `easy`/`medium`/`hard` | feeds priority score |
| color | string | hex `#RRGGBB` |
| isArchived | bool | archive instead of delete |
| createdAt, updatedAt | timestamp | |
| archivedAt | timestamp? | set on archive, cleared on restore |

### `tasks/{taskId}`
| Field | Type | Notes |
|---|---|---|
| courseId | string | must reference an existing course of the same user |
| title | string | required |
| description | string? | |
| type | enum `assignment`/`quiz`/`exam`/`project`/`revision`/`other` | |
| deadline | timestamp | date **and** time |
| priority | enum `low`/`medium`/`high` | student priority |
| estimatedMinutes | int > 0 | student-entered |
| remainingMinutes | int ≥ 0 | decremented by study logs; explicit task completion sets it to `0`, and completed-task metadata edits keep it `0` (D-039) |
| status | enum `pending`/`inProgress`/`completed` | **overdue is derived** (`now > deadline` and status != completed; D-025), never stored |
| source | enum `manual`/`ocr` | |
| createdAt, updatedAt | timestamp | |
| completedAt | timestamp? | set when the student marks complete |
| deletedAt | timestamp? | soft delete; write explicit `null` on create so the active-task query includes the document; excluded from active lists and planner |

### `classes/{classId}`
| Field | Type | Notes |
|---|---|---|
| courseId | string | |
| type | enum `lecture`/`tutorial`/`lab` | |
| dayOfWeek | int 1–7 | 1 = Monday, 7 = Sunday (ISO) |
| startMinute, endMinute | int 0–1440 | minutes from local midnight; `end > start` |
| location | string? | |
| createdAt, updatedAt | timestamp | |

### `availability/weekly`
`days: map<"1".."7", list<{startMinute:int, endMinute:int}>>`, `updatedAt`. The model writes all seven keys (empty list = not available). Intervals are normalised (sorted, overlapping/adjacent merged) on save. Recurring personal unavailability = gaps in this map.

### `availabilityOverrides/{YYYY-MM-DD}`
`localDate: string` (equals the document ID), `availableSlots: list<interval>?`, `blockedSlots: list<interval>`, `updatedAt`.
- **No override document**, or `availableSlots` absent/`null` ⇒ weekly availability applies (the model writes explicit `null`, D-028).
- **Override with `availableSlots` present** (even empty `[]`) ⇒ replaces weekly availability for that date; `[]` means "not available at all that day".
- `blockedSlots` are subtracted afterwards (dated busy periods). Timetable classes are always subtracted.

### `studySessions/{sessionId}`
`taskId`, `courseId`, `startAt`, `endAt` (timestamps), `plannedMinutes:int`, `status: planned/completed/missed/cancelled`, `isPinned: bool`, `planRevision: int`, `createdAt`, `updatedAt`.

### `studyLogs/{logId}`
`taskId`, `courseId`, `sessionId: string?`, `studiedAt: timestamp`, `actualMinutes: int > 0`, `method: timer/manual`, `notes: string?`, `createdAt`.
Idempotency: a log for a planned session uses a **deterministic ID derived from the session** (one log per session); a standalone manual log uses a generated unique ID.
Contract (SF-006, `lib/models/study_log.dart`): session log ID = `StudyLog.idForSession(sessionId)` = `session_<sessionId>`; a standalone log ID is generated once when the save starts, reused on retries, and may not start with `session_`. `actualMinutes > 0`, `studiedAt <= createdAt`, nullable fields written as explicit `null` (D-028). Logs are create-only. `StudyLogRepository.recordStudySession` returns `recorded` or `alreadyRecorded`.

### `settings/main`
`theme: light/dark/system`, `sessionMinutes: int` (default 50), `breakMinutes: int` (default 10), `dailyLimitMinutes: int` (default 240), `notifications: map` (per-type toggles and lead times), `updatedAt`.
`notifications` shape (SF-004, SF-029): `{deadline|exam|classReminder|studySession|missedSession: {enabled: bool}}`; `deadline` and `exam` also have `leadMinutes: int` (60, 1440, 2880 or 10080). A missing type reads as enabled and a missing `leadMinutes` as 1440 (D-049).

### `plannerState/current`
`planRevision:int`, `inputRevision:int`, `generatedFromInputRevision:int`, `horizonStart: timestamp?`, `horizonEnd: timestamp?`, `lastAcceptedAt: timestamp?`, `lastStudyLogId: string` (optional, D-053). Initialised at account creation (revisions = 0, no `lastStudyLogId`). `lastStudyLogId` is written only by the study-log transaction and names the log it created; the rules refuse any other change to it.

## Revisions and transactions
- **Every planning-affecting mutation** (task create/edit/delete/complete, duration/priority, course difficulty/archive, class, availability/override, preferences, profile time-zone change, session move, study log) increments `plannerState/current.inputRevision` **in the same batch/transaction**. A missed session is derived from its end time and is not a mutation (D-051). The existing SF-010 profile repository already performs the time-zone update and revision increment together; a name-only edit does not invalidate a proposal.
- Proposals live only in Riverpod state with the `inputRevision` and `planRevision` they were generated from.
- **Accept plan** (transaction): re-read `plannerState`; if `inputRevision` or `planRevision` differ from the proposal ⇒ reject as stale. Re-validate against current clock. Replace only active/future `planned` sessions; keep completed/missed/cancelled history; increment `planRevision`; set `lastAcceptedAt`.
- **Record study** (transaction, rules-enforced since D-053): if the log ID already exists ⇒ no-op (idempotent). A new session log needs a `planned` session. Otherwise write log, set `plannerState.lastStudyLogId` to its ID, set `remainingMinutes = max(0, remaining - actual)`, mark the linked session `completed` when applicable, bump `inputRevision` once. Task status is **not** changed to completed. This is the only workload decrement caused by studying; the separate explicit task-completion transaction sets `remainingMinutes = 0` under D-039 without creating or changing study logs.
- Allocating sessions never changes `remainingMinutes`.
- SF-024 (D-041/D-042): pending proposals exist only in Riverpod; capture both
  revisions around server-only query reads and re-check them inside the
  transaction, including on retries. Replace future planned sessions only;
  retain a valid pinned session's ID and all prior/ongoing session history.
  Revalidate the current clock and profile-zone constraints without changing
  persisted workload. Manual moves preserve identity and duration, automatically pin the session (SFP-49 / D-041 amendment), and
  update the session times, pin and `inputRevision` (once) in the same transaction. A
  rejected move/proposal has no writes. No schema changes.
- **Unpin session (SFP-50 / D-041):** transaction reads the owner-scoped session and requires planned status and start strictly after the current instant. Missing or ineligible sessions are rejected; eligible unpinned sessions return without writes. Only `isPinned` and `inputRevision` (increment once) change for a successful unpin. Duplicate requests, failed transactions and rejections do not add a revision. All session times and unrelated fields remain unchanged. No rescheduling or workload write; older proposals become stale.
- D-043: preserve an ongoing session unchanged when accepting a new plan;
  reserve its interval, break and applicable workload/budget during generation.
  A move leaves `generatedFromInputRevision` unchanged (the plan is out of
  date); changing the profile time zone invalidates any pending proposal.
- Offline/cross-device conflicts surface as errors; UI never reports success before the write commits.

## Query and index plan (to verify on the emulator)
| Query | Where | Index |
|---|---|---|
| Active courses | `courses` where `isArchived == false` order by `name` | composite (isArchived, name) |
| Active tasks by deadline | `tasks` where `deletedAt == null` order by `deadline` | composite (deletedAt, deadline) — or filter client-side for small data sets |
| Tasks of a course | `tasks` where `courseId == x` | single-field (auto) |
| Sessions in horizon | `studySessions` where `startAt >= h0 && startAt < h1` | single-field (auto) |
| Logs in range | `studyLogs` where `studiedAt >= a && studiedAt < b` | single-field (auto) |
| Logs of a task | `studyLogs` where `taskId == x` | single-field (auto) |

Statistics, overdue state and priority scores are **derived** — no aggregate collections.

## Local SQLite database (SFP-62, D-058)
The task drafts are stored only on the phone. Nothing here is sent to Firestore, and
nothing above changes. File `studyflow_local.db`, schema version 1,
opened by `lib/core/services/local_database.dart`.

| Column of `task_drafts` | Type | Rule |
|---|---|---|
| id | TEXT | random; `PRIMARY KEY (uid, id)` |
| uid | TEXT | owner; every statement of the repository names it |
| title | TEXT | required, not blank; the form allows 200 characters |
| notes | TEXT? | optional; blank is stored as null; the form allows 10,000 characters |
| createdAt | INTEGER | UTC milliseconds; never changes |
| updatedAt | INTEGER | UTC milliseconds; the list shows the newest first |

## Security rules
The baseline rules live in `/firestore.rules` and the indexes in `/firestore.indexes.json` (SF-002, D-021); `test/security/` proves them in the Firestore Emulator. SF-035 hardens them (field validation, delete restrictions). Original draft direction, kept for reference:
```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    function isOwner(uid) { return request.auth != null && request.auth.uid == uid; }
    match /users/{uid} {
      allow read, create, update: if isOwner(uid);   // + field/type validation (SF-035)
      allow delete: if false;
      match /{collection}/{docId} {
        allow read, write: if isOwner(uid)
          && collection in ['courses','tasks','classes','availability',
                            'availabilityOverrides','studySessions','studyLogs',
                            'settings','plannerState'];
        // SF-035: per-collection field whitelist, enum/range checks,
        // deny hard delete of tasks/courses, studyLogs create-only.
      }
    }
    match /{document=**} { allow read, write: if false; }
  }
}
```
Emulator tests must cover: unauthenticated denied, other-user denied, invalid payloads denied, illegal deletes denied, owner CRUD allowed. Never use test-mode open rules.

### SFP-39 PR B security boundary (D-021 amendment)

- Owner-only access remains for the profile and all nine collections; default
  deny remains everywhere else. Courses, tasks, and plannerState have exact
  canonical field whitelists, type/value checks, and immutable lifecycle fields.
  Courses cannot be hard-deleted, and tasks are terminal after soft deletion.
  A course reference for creation/normal task editing must be an active course
  of the same account. Completion/deletion of tasks in archived courses remain
  permitted; completed-task metadata edits preserve completedAt and zero
  workload. Estimate edits preserve persisted study progress.
- All planning-relevant writes require the atomic revision fence. Classes,
  availability/overrides, profile-zone and planning settings changes are fenced;
  this is not general payload validation for unrelated modules. Accepted plan
  writes use the separate planRevision fence. Session validation checks shape,
  duration, relevant transition fields, and prevents edits/deletes of persisted
  non-planned history. Full schedule legality (profile zone, availability,
  breaks, deadlines, past/ongoing and derived missed status) remains in the
  repository; rules do not run the engine or substitute server time for its
  injected clock. A malicious owner can still forge their own plan/session
  data within the rule-level constraints.
- An owner can advance their own inputRevision by exactly one independently
  (M1-approved Option A); this can cause unnecessary staleness but cannot
  grant access to another student. Rules do not prove a corresponding
  mutation exists. The same plan state transition can represent an empty
  accepted plan. Task workload-only updates and session completion require the newly bound
  D-053 log (SFP-59 #58). Immutable logs and the optional legacy-compatible
  lastStudyLogId marker remain protected.
- No production deployment in PR B. No claim of protection against a privileged
  administrator, malicious writes to unrelated module payloads, or existing
  malformed data repair. Final acceptance requires combined PR B/C verification; SFP-43 and SFP-40
  remain gated on full integration.

- Review v3: a plan session operation uses two explicit state document reads
  (before and after), not per-session reference reads. Rules cannot prove
  task/course association or full schedule legality; the repository does so.
  Firestore documents 10 access calls per operation and 20 per atomic request,
  with some cached reads excluded. The emulator's 60-session/118-write test
  is useful regression evidence, not proof of production caching. Verify in
  an explicitly isolated, free-tier, synthetic-only project before merge;
  never use the production project. No arbitrary session cap or chunking.
