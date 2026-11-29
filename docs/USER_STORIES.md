# User stories & acceptance criteria baseline
These are the 34 prior planning stories. `JIRA_BACKLOG.json` decomposes them into implementation tasks (including non-story foundation, integration and QA). Acceptance criteria here define the product; Jira task-specific criteria define each incremental deliverable.

| ID | Story (As a university student, I want to...) | Acceptance criteria |
|---|---|---|
| US-01 | Create an account | Email/password signup, validate input, handle duplicate email, empty academic data |
| US-02 | Login and logout | Valid login, safe wrong-credential errors, logout and clear user-specific state |
| US-03 | Manage profile | Edit basic personal data, optional university, only own account data |
| US-04 | Add/edit courses | Save course name, code, color, instructor/difficulty and optional credit hours, edit valid data |
| US-05 | View course details | Show associated tasks, classes and derived progress |
| US-06 | Archive/restore courses | Remove from active lists without destroying historical data; restore permitted |
| US-07 | Create academic tasks | Required course/title/type/deadline/priority/positive duration; appears on tasks/calendar and planner inputs |
| US-08 | Edit/delete tasks | Validate edits, preserve history on soft delete, update calendar and planning input revision |
| US-09 | Track task status | Pending/in progress/completed; dynamically identify overdue based on exact date and time |
| US-10 | Search/filter tasks | Search by title and filter by course/status/type/priority |
| US-11 | Manage weekly timetable | Add/edit/delete lecture/tutorial/lab recurrence with time conflict validation |
| US-12 | View academic calendar | Weekly and daily detail showing classes, deadlines, personal blocks and accepted sessions |
| US-13 | Manage availability | Weekly slots, date overrides and busy periods with valid ranges; affect planner |
| US-14 | Configure study preferences | Preferred session/break length and maximum daily study minutes; validate and persist |
| US-15 | Generate study plan | Rolling seven calendar days; plan respects inputs, deadlines, capacity, constraints |
| US-16 | Prioritize tasks | Hybrid user priority, urgency, course difficulty and remaining workload; deterministic explanations |
| US-17 | Identify workload risk | Partial feasible allocation and actionable warnings; distinguish after-horizon backlog |
| US-18 | Review rescheduling | Generate revised proposal after relevant changes; explicit accept/reject; preserve history and reject stale proposal |
| US-19 | Move study sessions manually | Validate move against all scheduling constraints; revalidate pins on changes |
| US-20 | Capture/select academic image | Camera/gallery picker, preview, permissions and cancellation |
| US-21 | Extract academic task | English OCR and Dart parser extracts one task only; no invented data |
| US-22 | Review/save OCR result | Edit/fill missing course/title/deadline/type/description, enter duration/priority, explicit confirmation, save once |
| US-23 | Recover from invalid OCR | Unreadable/missing data surfaced; retry/cancel; discard app-created temporary image only |
| US-24 | Use focus timer | Start/pause/resume/finish; record duration exactly once with confirmation |
| US-25 | Log study manually | Positive actual duration, course/task association, date and optional notes; save actual work |
| US-26 | Track remaining workload | Atomic workload update, no negative remaining, exhausted-estimate prompt, task completion remains manual |
| US-27 | Receive reminders | Deadline/exam/class/study-session reminders, Android permissions and preferences |
| US-28 | Manage reminders | Update/cancel scheduled notifications on changes; no duplicate reminders |
| US-29 | Detect missed session | Notify when detected, respect preferences, propose recovery without automatic overwrite |
| US-30 | View dashboard | Today classes, deadlines, overdue, next study session, progress, relevant quick actions |
| US-31 | View progress | Correct task/course completion and planned/completed counts from real data |
| US-32 | View statistics | Daily and per-course actual study time, clear empty state |
| US-33 | Change theme | Light/dark/system with consistent Material 3 tokens |
| US-34 | Manage settings | Save and apply study/notification preferences and availability |
