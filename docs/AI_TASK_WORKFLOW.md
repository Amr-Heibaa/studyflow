# AI task workflow — kickoff checklist and handoff template

Use this for every Jira issue, whether you code by hand or with an AI agent.

## 1. Copy-paste kickoff prompt (any agent)
> Read AGENTS.md, README.md, docs/GETTING_STARTED.md and docs/AI_TASK_WORKFLOW.md. My assigned Jira issue is **<KEY>-__** (stable ID **SF-___**, role **M_**). Locate the issue in docs/planning/JIRA_MAPPING.json and docs/planning/JIRA_BACKLOG.json, read the live Jira issue if you are authorized, and check the real status of every blocker and whether its PR is merged to develop. Explain the issue, the relevant design/schema/architecture docs, what I need to implement, and the test plan. Ask me only if a dependency or requirement is missing. Do not implement unrelated tasks or assume blockers are done. After I approve your plan, work only on this issue and report tests and blockers honestly.

## 2. Kickoff checklist
1. **Identify**: Jira key ↔ SF ID ↔ role from `docs/planning/JIRA_MAPPING.json`.
2. **Read the issue**: live Jira (authoritative) or `JIRA_BACKLOG.json` snapshot → objective, implementation tasks, acceptance criteria, `waitsFor`, `expectedPaths`, user stories.
3. **Check blockers**: every direct blocker (Jira *is blocked by*) must be **Done** *and* merged to `develop`. If not: stop, tell the human which key blocks you. Jira does not enforce links automatically — this check is the enforcement.
4. **Sync**: `git checkout develop && git pull` then `git checkout -b feature/<KEY>-__-short-slug`.
5. **Read context on demand**: spec section, `ARCHITECTURE.md`, plus `DATABASE_DESIGN.md` / `SCHEDULING_ENGINE.md` / `UI_UX_DESIGN.md` / `TESTING_PLAN.md` as relevant; open the prototype screen(s) for UI tasks.
6. **Plan**: list files to touch (inside `expectedPaths`), contracts used, tests to add. Get human approval. Anything touching shared models/schema/navigation/dependencies ⇒ coordinate with owners and record in `DECISIONS.md`.
7. **Implement** only this issue; keep the PR small.
8. **Verify**: `dart format --output=none --set-exit-if-changed .` · `flutter analyze` · `flutter test` · relevant emulator/device checks. Keep the real output.
9. **PR** to `develop` using the template; title `<KEY>-__: <summary>`. Move Jira to *In Review* only when the human agrees.

## 3. Handoff / report template
```
Issue: <KEY>-__ (SF-___, M_)   Branch: feature/<KEY>-__-slug   PR: <url or "not opened">
Implemented:
- …
Acceptance criteria:
- [x] … (evidence: test name / screenshot)
- [ ] … (why not)
Commands run and results:
- dart format … → exit 0
- flutter analyze … → No issues found
- flutter test … → N passed / M failed (names)
Changed files: …
Contracts/docs changed: none | <file + DECISIONS.md entry>
Blockers / open questions: …
Next action: …
```
Never write "done" or "passed" for something that was not executed.

## 4. Jira status usage
To Do → In Progress (you start) → In Review (PR open) → Testing (verified on emulator/device, if the workflow has it) → Done (PR merged + acceptance criteria evidenced). Use the statuses that actually exist on the Jira board; see `PROJECT_PLAN.md`.
