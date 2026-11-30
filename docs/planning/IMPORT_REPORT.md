# Jira import report

**Status: imported and verified (2026-11-30).**

- Site: https://miuegypt-team-jc11ixpq.atlassian.net
- Space: **SFP** — “StudyFlow - Mobile Project” (business, team-managed, Project management template, Open access)
- Board: https://miuegypt-team-jc11ixpq.atlassian.net/jira/core/projects/SFP/board
- Structure copied from the **ClearQuery** space (CQP) on the same site. CQP was only read; after the import it still has 38 issues and none were modified.

## How the ClearQuery structure was applied
| ClearQuery | StudyFlow (SFP) |
|---|---|
| Sprint = Workstream issue “Sprint N — Name” with start/due date | Workstreams SFP-1 … SFP-4 |
| Task `[CODE] Title`, parent = sprint Workstream | Task `[SF-xxx] Title`, parent = sprint Workstream |
| Labels: sprint label + category | `studyflow-sN` + role label (`m1-core-auth` … `m5-ocr-tracking`) |
| Start date + due date per task | Start/due = sprint start/end (backlog has no per-task dates) |
| Statuses To Do / In Progress / Done | same |
| Blocks / is blocked by links | same |

## Results (read back after creation)
| Item | Expected | Created | Verified |
|---|---:|---:|---:|
| Workstreams (sprints) | 4 | 4 | 4 — SFP-1 S0 (30 Nov–2 Dec), SFP-2 S1 (3–9 Dec), SFP-3 S2 (10–15 Dec), SFP-4 S3 (16–18 Dec) |
| Tasks | 41 | 41 | 41 — SFP-5 … SFP-45 (`SF-nnn` → `SFP-(nnn+4)`) |
| Children per sprint | 8 / 15 / 12 / 6 | same | same |
| Blocks links | 130 | 130 | 130 — 0 missing, 0 extra, 0 duplicates |
| Status | To Do | To Do | all 45 |
| Priority | High | High | all 41 tasks |
| Assignee | — | none | pending member ↔ role mapping |

Pilot link checked first: SFP-5 (SF-001) *blocks* SFP-6 (SF-002); SFP-6 *is blocked by* SFP-5.

Each task description contains: stable ID, role, story points (provisional), sprint, user stories, objective, implementation tasks, acceptance criteria (checklist), WAITS FOR with real SFP keys, expected code/doc paths, Definition of Done, repository link and workflow note.

## Not done / differences
- No story-point field exists in this business space (same as ClearQuery) → points are in the description.
- No Jira sprint objects (business space); sprints are Workstreams, as in ClearQuery.
- Assignees not set (member mapping not provided).
- Import method: Jira REST API from the owner's signed-in browser session (the Atlassian connector in the setup session is not authorized for this site).

## History
An earlier partial import on a different Atlassian site was deleted by the owner on 2026-11-29; none of its keys are used.
