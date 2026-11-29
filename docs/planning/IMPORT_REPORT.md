# Jira import report

**Status: pending — no Jira objects currently exist for this repository.**

## Current state (2026-11-29)
| Item | Expected | Created & live | Notes |
|---|---:|---:|---|
| Jira site | 1 dedicated site | 0 | Owner is setting up a new site, separate from all existing Atlassian projects |
| Scrum project / board | 1 / 1 | 0 / 0 | Key to be chosen by the owner |
| Sprints | 4 | 0 | Dates: S0 30 Nov–2 Dec, S1 3–9 Dec, S2 10–15 Dec, S3 16–18 Dec (inclusive, Africa/Cairo) |
| Tasks | 41 | 0 | Seed: `JIRA_BACKLOG.json` |
| Blocks links | 130 | 0 | Direct dependencies only |
| Assignees | 41 | 0 | Member ↔ role mapping not yet provided |

## History
- A first project was created on a shared Atlassian site and partially imported (4 sprints, 12 tasks, 0 links). The owner **deleted it** because Jira must live on its own dedicated site. None of those keys are valid; none are referenced in this repository.

## Backlog validation (executed locally)
41 unique stable IDs · 130 direct dependency links · 0 dangling references · 0 cycles · 0 prerequisites in a later sprint · US-01…US-34 all covered · 169 story points (S0 30 / S1 67 / S2 52 / S3 20) · all `Task` / `High`.

## Import procedure (for when the new site is connected)
1. Verify site, project key, Scrum board ID, issue type `Task`, priority `High`, story-point field, `Blocks` link type (inward *is blocked by*).
2. Find or create the four sprints by exact name (future state; none started).
3. Search by label `sf-xxx` before creating each task (no duplicates); create in SF order; record key in `JIRA_MAPPING.json` after each.
4. Descriptions include Objective, User Stories, Implementation Tasks, Acceptance Criteria, WAITS FOR (with real keys), expected paths, Definition of Done, repo link.
5. Create 130 `Blocks` links (blocker *blocks* dependent), pilot one link first and verify both directions.
6. Read back sprints, membership, descriptions, links; update this report and `JIRA_MAPPING.json`.
