# StudyFlow — Status

Actual state only. Live task status is in Jira; this file records setup facts, blockers and gaps.

## Setup state (2026-11-29)
<!-- GEN:STATUS -->
- Jira: space SFP 'StudyFlow - Mobile Project' on miuegypt-team-jc11ixpq.atlassian.net, same structure as ClearQuery (2026-11-30).
- Jira import verified by read-back: 4 Workstreams (SFP-1..4), 41 Tasks (SFP-5..45, SF-nnn -> SFP-(n+4)), 130/130 Blocks links, all To Do, priority High, unassigned.
- ClearQuery (CQP) only read; 38 issues, none modified.
- GitHub: public repo Amr-Heibaa/studyflow (made public 2026-11-30); branches main and develop.
- CI run #3/#4/#5 (Flutter 3.50.1 / Dart 3.14.0): format PASSED, analyze PASSED, flutter test PASSED (1 test), Android build SKIPPED (android/ not generated). First runs #1/#2 failed at analyze (fixed with material_ui).
- Nothing was executed locally in the setup environment (no Flutter SDK available there).
- android/ and pubspec.lock not committed yet (SF-001 follow-up).
- Branch protection: ruleset 'Protect main and develop' active - PR + 1 approval + required check 'Format, analyze, test', no force push/deletion; admin bypass for pull requests only.
<!-- /GEN:STATUS -->

## Known gaps / blockers
- **No local Flutter verification during setup**: the setup environment had no Flutter/Dart/Android SDK and could not download them. `pub get`, `analyze`, `test`, APK build were not run there. First real verification = CI.
- **`android/` not generated** and **`pubspec.lock` not committed** yet — SF-001 follow-up (see `GETTING_STARTED.md` §4).
- **Firebase** not configured — SF-002 (needs owner authorization).
- **Team member ↔ role mapping** not provided — all Jira issues unassigned with role labels.
- **Open decisions**: D-P02 … D-P05, D-P07 in `DECISIONS.md`.

## Application features
None implemented. The app shows a placeholder screen with the tagline. All 41 Jira tasks are To Do.
