# StudyFlow — repository instructions for humans and AI agents

This is the **single canonical instruction file** for every AI coding agent (Claude Code, Copilot, Cursor, Gemini, Codex, …) and for humans. Other agent files only point here.

You are working on a five-student university Flutter project, **Android-first**. Do not expand product scope or rewrite unrelated modules. **Jira is the source of truth for work/status** (space **SFP** “StudyFlow - Mobile Project” on `https://miuegypt-team-jc11ixpq.atlassian.net`). **GitHub is the source of truth for code, approved specification, decisions and tests.** Design source: `docs/design/StudyFlow_Prototype_V1.2.html` — a mock interactive prototype (simulated date and logic), **not** production code and not a source of real credentials.

## Identifiers you will see
- **Stable task ID** `SF-001` … `SF-041`: from the planning backlog; never changes.
- **Jira key** `SFP-<n>`: the real issue key (`SFP-n`; stable ID `SF-nnn` maps to `SFP-(nnn+4)`, e.g. SF-001 → SFP-5; sprints are Workstreams SFP-1…SFP-4). Mapping lives in `docs/planning/JIRA_MAPPING.json` (`tasks[<SF-ID>].jiraKey`). The Jira summary is `[SF-xxx] Title`; its parent is the sprint Workstream.
- **Roles** `M1`–`M5` (Jira labels `m1-core-auth`, `m2-academic-analytics`, `m3-calendar-notifications`, `m4-smart-planner`, `m5-ocr-tracking`; sprint labels `studyflow-s0`…`s3`): M1 Lead/Core/Auth/Profile/Dashboard/Settings, M2 Courses/Tasks/Analytics, M3 Calendar/Availability/Notifications, M4 Planner engine, M5 OCR/Study tracking. Real people per role: `docs/TEAM_DISTRIBUTION.md`.
- **User stories** `US-01`–`US-34` (`docs/USER_STORIES.md`), **requirements** `FR-01`–`FR-11` (`docs/REQUIREMENTS.md`), **screens** `S01`–`S26` (`docs/UI_UX_DESIGN.md`), **engine tests** `TC-01`–`TC-18` (`docs/SCHEDULING_ENGINE.md`).

## Before work
1. Read `README.md` and `docs/GETTING_STARTED.md`. Read `docs/PROJECT_SPEC.md` for product constraints and `docs/ARCHITECTURE.md` for code/contract conventions. Read **only** the detailed docs relevant to the task: `DATABASE_DESIGN.md`, `SCHEDULING_ENGINE.md`, `UI_UX_DESIGN.md`, `TESTING_PLAN.md`.
2. Find the assigned Jira key or SF ID in `docs/planning/JIRA_MAPPING.json` and the full description in `docs/planning/JIRA_BACKLOG.json` (`issues[].id`). Read objective, implementation tasks, acceptance criteria, `waitsFor` (direct blockers) and `expectedPaths`. If you can access Jira, read the live issue — it wins over the snapshot. If you cannot, use the snapshot and **ask the human to confirm the real status of every blocker**. Never assume a dependency is Done from a file, a branch or an unmerged PR.
3. Check `git status` and current branch; verify prerequisite PRs are **merged to `develop`**. Propose changes and a test approach before editing. If acceptance criteria conflict with approved scope/schema, flag the discrepancy and request an explicit decision. Do not invent requirements.
4. Work **only on the assigned issue**. Do not change schema, shared models, public contracts, navigation or dependencies without coordination/approval (`docs/DECISIONS.md`). Do not commit, push or transition Jira without the human's authorization. Never force push or overwrite unrelated changes.

## Non-negotiable product/technical rules
- Firebase email/password; all data under `/users/{uid}`; owner-only rules. New accounts start empty; demo data must be explicitly labeled. **No secrets or service-account keys** in code, prompts, logs, Jira or commits. No fake `firebase_options.dart`.
- Riverpod 3 + feature-based lightweight MVVM/Repository. **Widgets never call Firestore directly.** Shared pure models and enums defined once in `lib/models/`. Repositories own timestamp mapping, atomic writes and validation. Inject time (`Clock`) in tests; use real device time and the student's IANA time zone at runtime.
- Planner is **pure deterministic Dart** (no Flutter/Firebase imports), rolling seven calendar days starting today. Respect availability, classes, busy periods, past time, deadlines, breaks, remaining workload and daily limit. Protect imminent deadlines while applying hybrid priority. Revalidate pinned sessions. Student explicitly accepts a revised plan; never silently replace an accepted plan; preserve history; reject stale proposals. Increment `inputRevision` atomically on every planning-affecting mutation.
- Focus/manual study logging is **idempotent**: store actual minutes and decrement `remainingMinutes` (never below 0) in one transaction. Finishing a session never marks the task complete. Never decrement persisted workload on mere planning.
- English on-device OCR (ML Kit) + Dart parser; **one task per scan**; student review/confirmation; no invented fields; delete only temporary images the app created. No image upload, external LLM API or new AI modules.
- Material 3, light/dark/system, approved palette (primary `#635BDB`). Validate inputs; handle loading, empty, error and permission states. Archive courses and soft-delete tasks (history preserved). Statistics derived from real logs/tasks/sessions — no aggregate collections.
- **Out of scope** (do not add): chatbot, Arabic OCR, multi-task scan, image storage, university portal, AI quiz/summary, GPA, social, gamification, multiple active semesters, behavior prediction, iOS-specific work, paid AI/custom backend.

## Development workflow
- Branch from latest `develop`: `feature/<JIRA-KEY>-short-slug` (or `fix/…`, `docs/…`), e.g. `feature/SFP-15-course-repository` (SF-011). Commit messages start with the Jira key: `SFP-15: add course repository`. PR to `develop` with Jira key, acceptance-criteria checklist and **actual** test output. Release PR `develop → main` only after lead approval. No direct pushes to `main`.
- Baseline checks (must pass locally and in CI): `dart format --output=none --set-exit-if-changed .`, `flutter analyze`, `flutter test`. Add emulator/integration/Android checks where relevant. **Never claim a test passed if it was not executed.** Test with mock repositories or the Firebase Emulator, never real student data.
- If a contract/decision changes, update the relevant doc and append to `docs/DECISIONS.md`; record gaps in `docs/STATUS.md`. Keep task status in Jira, not in GitHub Issues.

## Report back
Summarize implemented items, actual test commands and outputs, changed files, acceptance criteria met/unmet, blockers and next action; mention branch/PR/Jira key only if actually created. If blocked, stop at the boundary and say what is needed. Kickoff checklist and handoff template: `docs/AI_TASK_WORKFLOW.md`.
