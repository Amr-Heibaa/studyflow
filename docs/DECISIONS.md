# StudyFlow — Decision log

Rules: append-only; each entry has an ID, date (Africa/Cairo), status (**Confirmed** = approved by team lead/owner; **Proposed** = needs approval), decision, reason. Changing a confirmed decision requires a new entry that supersedes it.

## Confirmed (from the approved planning baseline V1.0)
| ID | Date | Decision | Reason |
|---|---|---|---|
| D-001 | 2026-11-29 | Android Flutter app; Material 3; light/dark; Android first | Course and team scope |
| D-002 | 2026-11-29 | Firebase email/password auth; all data under `/users/{uid}`; owner-only rules | Data isolation |
| D-003 | 2026-11-29 | Riverpod 3; feature-first lightweight MVVM + repositories; no Firestore in widgets | Testability, team parallelism |
| D-004 | 2026-11-29 | Pure deterministic Dart planner, rolling 7 days from today, hybrid score + deadline protection, explicit accept | Baseline spec |
| D-005 | 2026-11-29 | English on-device ML Kit OCR, one task per scan, no stored images, no external LLM | Privacy, scope |
| D-006 | 2026-11-29 | Study-session completion separate from task completion; idempotent logs | Data integrity |
| D-007 | 2026-11-29 | Exclusions list in `REQUIREMENTS.md` | Scope control |
| D-008 | 2026-11-29 | Jira is the status source of truth; GitHub for code/docs; no GitHub Issues duplication | Single source of truth |
| D-009 | 2026-11-29 | Branching: `main` (release), `develop` (integration), `feature|fix|docs/<JIRA-KEY>-slug`; PRs to develop with review + CI | Team workflow |

## Confirmed during setup (by project owner, 2026-11-29)
| ID | Decision |
|---|---|
| D-S01 | GitHub repository `Amr-Heibaa/studyflow`; made **public** by the owner on 2026-11-30 so branch protection can be enforced (history scanned first: no secrets, only noreply emails) |
| D-S02 | Jira space **SFP** “StudyFlow - Mobile Project” on `https://miuegypt-team-jc11ixpq.atlassian.net`, created 2026-11-30 with the **same structure as the ClearQuery space** (business, team-managed, Project management template, Open access). ClearQuery was only read, never modified. An earlier attempt on another site was deleted by the owner and is not used |
| D-S03 | Android application ID **`edu.miu.studyflow`** |
| D-S04 | Members (2026-12-01): M1 Amr Heiba (team lead), M2 Abdallah ELSayed, M3 Abdelrahman Selim, M4 Sayed Abdo, M5 George Bassem. Jira assignee = owner |
| D-S05 | Nothing is moved to In Progress by the setup agent; all 45 issues start **To Do** |
| D-S09 | Ruleset “Protect main and develop” (active): PR required with 1 approval, required check `Format, analyze, test`, no force push, no deletion; Repository admin may bypass **for pull requests only** |
| D-S10 | Balanced redistribution approved by the lead (2026-12-01): 7/8/9/8/9 tasks, 31(+lead)/34/35/34/35 SP; six tasks re-owned (SF-002, SF-010 → M3; SF-023, SF-033 → M5; SF-024 → M2; SF-031 → M4). Jira descriptions and the backlog snapshot keep the planned role; role labels follow the new owner |
| D-S08 | Like ClearQuery: sprints = **Workstream** issues SFP-1…SFP-4 with start/due dates and label `studyflow-sN`; tasks = **Task** issues parented to their sprint, start/due = sprint dates, labels `studyflow-sN` + role (`m1-core-auth`, `m2-academic-analytics`, `m3-calendar-notifications`, `m4-smart-planner`, `m5-ocr-tracking`); statuses To Do / In Progress / Done; story points kept in the description (no story-point field in this space) |
| D-S06 | Flutter pinned to **3.50.1** / Dart 3.14.0 (as reported by the first CI run); `sdk: ^3.14.0` |
| D-S07 | Material widgets imported from the official `material_ui` package (`^1.11.1`, publisher flutter.dev) because Flutter 3.47+ deprecates `package:flutter/material.dart`; required for `flutter analyze` to pass |

## Confirmed during development
| ID | Date | Decision | Reason |
|---|---|---|---|
| D-010 | 2026-12-03 | **Temporary typography deviation (SF-007):** the app uses the platform default font (Roboto on Android) instead of the approved **Inter**. Inter stays the approved design font. Integration point: `AppTheme.fontFamily` in `lib/core/theme/app_theme.dart` (set to `'Inter'` once the font is delivered per D-P05). No font asset or package added in SF-007 | Lead approved: no `pubspec.yaml`/`pubspec.lock` change while Sprint 0 tasks add dependencies in parallel |
| D-011 | 2026-12-03 | **Approves D-P06.** Urgent text on its tinted background uses `#B91C1C` (light theme, `StudyFlowColors.onUrgentTint`) instead of the prototype's `#DC2626`. The rest of the semantic palette is unchanged: urgent fill/dot/error `#EF4444`, success `#14B8A6` / text `#0F766E`, warning `#F59E0B` / text `#B45309`. Dark theme urgent text on tint stays `#F87171`. Text-on-tint contrast ≥ 4.5:1 in both themes is enforced by `test/widgets/theme_test.dart` | `#DC2626` reaches only 4.2:1 on the urgent tint (WCAG AA small text needs 4.5:1); `#B91C1C` reaches 5.7:1. Approved by the team lead |

## Proposed — need team-lead approval
| ID | Proposal | Why it matters |
|---|---|---|
| D-P02 | Commit `firebase_options.dart` / `google-services.json` **or** have each developer generate them (SF-002) | Native Firebase config is not a secret, but committing it needs explicit approval |
| D-P03 | Overdue boundary: is a task overdue when `now == deadline` (inclusive) or only after (exclusive)? | TC-14 needs one rule; spec says "exact timestamp" without choosing |
| D-P04 | Firestore rules/index files live at repo root (created by SF-002), with only a draft direction in `DATABASE_DESIGN.md` until then | Avoid presenting untested rules as configured |
| D-P05 | Inter font delivery: bundled asset vs `google_fonts` package | Offline behaviour, dependency count |
| D-P06 | **Approved 2026-12-03 → D-011.** Urgent text on tinted surfaces: `#B91C1C` instead of the prototype's `#DC2626` (light theme, `StudyFlowColors.onUrgentTint`; fill `#EF4444` unchanged) | `#DC2626` reaches only 4.2:1 on the urgent tint (WCAG AA small text needs 4.5:1); `#B91C1C` reaches 5.7:1 |
