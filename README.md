# StudyFlow

**Plan smarter. Study better.** — an Android Flutter app for university students: academic organizer, adaptive 7-day study planner and English OCR task scanner. University team project (5 members), Mobile Application Development (Flutter).

> Status: **foundation only**. No application features are implemented yet. Live task status: Jira space **SFP** — https://miuegypt-team-jc11ixpq.atlassian.net/jira/core/projects/SFP/board Setup facts and blockers: [`docs/STATUS.md`](docs/STATUS.md).

## Quick start for team members
1. Get access (GitHub collaborator + Jira project) from the team lead.
2. Install the toolchain and run the app: [`docs/GETTING_STARTED.md`](docs/GETTING_STARTED.md).
   ```bash
   git clone https://github.com/Amr-Heibaa/studyflow.git
   cd studyflow && git checkout develop
   flutter pub get && flutter analyze && flutter test
   ```
3. Take **your assigned Jira issue** (`SFP-<n>`). Find its stable ID (`SF-xxx`), blockers and description in [`docs/planning/JIRA_MAPPING.json`](docs/planning/JIRA_MAPPING.json) and [`docs/planning/JIRA_BACKLOG.json`](docs/planning/JIRA_BACKLOG.json).
4. Check that **every blocker is Done and merged to `develop`**. If not, don't start.
5. Branch `feature/SFP-<n>-short-slug`, read only the relevant docs, implement **only that issue**, run format/analyze/test, open a PR to `develop` with the Jira key and real test output.

### Copy-paste prompt for any AI coding agent
> Read AGENTS.md, README.md, docs/GETTING_STARTED.md and docs/AI_TASK_WORKFLOW.md. My assigned Jira issue is **SFP-__** (stable ID **SF-___**, role **M_**). Locate the issue in docs/planning/JIRA_MAPPING.json and docs/planning/JIRA_BACKLOG.json, read the live Jira issue if you are authorized, and check the real status of every blocker and whether its PR is merged to develop. Explain the issue, the relevant design/schema/architecture docs, what I need to implement, and the test plan. Ask me only if a dependency or requirement is missing. Do not implement unrelated tasks or assume blockers are done. After I approve your plan, work only on this issue and report tests and blockers honestly.

Agents: Claude Code reads `CLAUDE.md` (imports `AGENTS.md`), Copilot reads `.github/copilot-instructions.md`, Cursor reads `.cursor/rules/studyflow.mdc`, Gemini CLI reads `GEMINI.md`. Not every agent auto-loads these — the prompt above always works.

## Documentation map
| Doc | What's in it |
|---|---|
| [`AGENTS.md`](AGENTS.md) | Canonical rules for humans and AI agents |
| [`docs/PROJECT_SPEC.md`](docs/PROJECT_SPEC.md) | Approved product + technical baseline V1.0 |
| [`docs/REQUIREMENTS.md`](docs/REQUIREMENTS.md) | FR-01–11, NFRs, scope in/out, story→task traceability |
| [`docs/USER_STORIES.md`](docs/USER_STORIES.md) | US-01–34 with acceptance criteria |
| [`docs/UI_UX_DESIGN.md`](docs/UI_UX_DESIGN.md) | Screens S01–S26, navigation, tokens, mock vs real |
| [`docs/design/StudyFlow_Prototype_V1.2.html`](docs/design/StudyFlow_Prototype_V1.2.html) | Approved interactive prototype (open in a browser; mock logic) |
| [`docs/DATABASE_DESIGN.md`](docs/DATABASE_DESIGN.md) | Firestore paths, fields, enums, revisions, transactions, indexes, rules direction |
| [`docs/SCHEDULING_ENGINE.md`](docs/SCHEDULING_ENGINE.md) | Planner algorithm, scoring, deadline protection, TC-01–18 |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | Layers, folder tree, repository/provider contracts, dependencies |
| [`docs/TEAM_DISTRIBUTION.md`](docs/TEAM_DISTRIBUTION.md) | Roles M1–M5, ownership, reviewers |
| [`docs/PROJECT_PLAN.md`](docs/PROJECT_PLAN.md) | Sprints, dates, Git/Jira workflow, dependency gates |
| [`docs/TESTING_PLAN.md`](docs/TESTING_PLAN.md) | Test levels, cases, Definition of Done |
| [`docs/AI_TASK_WORKFLOW.md`](docs/AI_TASK_WORKFLOW.md) | Task kickoff checklist and handoff template |
| [`docs/DECISIONS.md`](docs/DECISIONS.md) | Confirmed and proposed decisions |
| [`docs/STATUS.md`](docs/STATUS.md) | Actual setup state and blockers |
| [`docs/FOUNDATION_HANDOFF.md`](docs/FOUNDATION_HANDOFF.md) | Sprint 0 foundation baseline: entry points, shared contracts, fakes and next task per owner |
| [`docs/planning/`](docs/planning/) | Backlog snapshot (JSON/MD), Jira key mapping, import report |

## Tech stack
Flutter 3.50.1 (stable) · Dart · Riverpod 3 · Firebase Auth + Cloud Firestore · Google ML Kit text recognition (on-device) · flutter_local_notifications · Material 3. Android application ID `edu.miu.studyflow`.

## Branches
`main` = stable releases · `develop` = integration · `feature|fix|docs/SFP-<n>-slug` = work branches. PRs to `develop`, CI must pass. Direct pushes to `main` and `develop` are blocked by a ruleset: open a PR, get 1 approval and a green `Format, analyze, test` check.
