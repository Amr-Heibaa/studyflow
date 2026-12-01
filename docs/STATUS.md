# StudyFlow — Status

Actual state only. Live task status is in Jira; this file records setup facts, blockers and gaps.

## Setup state (2026-11-29)
<!-- GEN:STATUS -->
- Jira: space SFP 'StudyFlow - Mobile Project' on miuegypt-team-jc11ixpq.atlassian.net, same structure as ClearQuery (2026-11-30).
- ClearQuery (CQP) only read; 38 issues, none modified.
- GitHub: public repo Amr-Heibaa/studyflow (made public 2026-11-30); branches main and develop.
- CI run #3/#4/#5 (Flutter 3.50.1 / Dart 3.14.0): format PASSED, analyze PASSED, flutter test PASSED (1 test), Android build SKIPPED (android/ not generated). First runs #1/#2 failed at analyze (fixed with material_ui).
- Nothing was executed locally in the setup environment (no Flutter SDK available there).
- android/ and pubspec.lock not committed yet (SF-001 follow-up).
- Branch protection: ruleset 'Protect main and develop' active - PR + 1 approval + required check 'Format, analyze, test', no force push/deletion; admin bypass for pull requests only.
- Jira assignments (2026-12-01): all 41 tasks assigned and verified - M1 Amr Heiba 7 / 31 SP, M2 Abdallah ELSayed 8 / 34, M3 Abdelrahman Selim 9 / 35, M4 Sayed Abdo 8 / 34, M5 George Bassem 9 / 35; role labels updated; descriptions, links, dates unchanged.
<!-- /GEN:STATUS -->

## Known gaps / blockers
- **No local Flutter verification during setup**: the setup environment had no Flutter/Dart/Android SDK and could not download them. `pub get`, `analyze`, `test`, APK build were not run there. First real verification = CI.
- **`android/` not generated** and **`pubspec.lock` not committed** yet — SF-001 follow-up (see `GETTING_STARTED.md` §4).
- **Firebase** not configured — SF-002 (needs owner authorization).
- **GitHub collaborators**: only the lead's account is known; invite M2–M5 when they share their GitHub usernames.
- **Open decisions**: D-P02 … D-P05 in `DECISIONS.md`.

## Application features
None implemented. The app shows a placeholder screen with the tagline. All 41 Jira tasks are To Do.
