# StudyFlow — Status

Actual state only. Live task status is in Jira; this file records setup facts, blockers and gaps.

## Setup state (2026-11-29)
<!-- GEN:STATUS -->
- Jira: pending - owner is setting up a new dedicated Jira site; no Jira objects referenced by this repo exist yet.
- GitHub: private repo Amr-Heibaa/studyflow created 2026-11-29; branches main and develop pushed.
- CI run #1/#2 (commit ddcbcab): FAILED at flutter analyze - package:flutter/material.dart deprecated in Flutter 3.47+ (format passed, tests skipped).
- CI run #3 on develop (commit 5bf139a, Flutter 3.50.1 / Dart 3.14.0): format PASSED, analyze PASSED, flutter test PASSED (1 test), Android build SKIPPED (android/ not generated).
- Nothing was executed locally in the setup environment (no Flutter SDK available there).
- android/ and pubspec.lock not committed yet (SF-001 follow-up; CI uploads the resolved lock as artifact 'pubspec-lock').
- Branch protection: not configured yet (awaiting owner approval, D-P06).
<!-- /GEN:STATUS -->

## Known gaps / blockers
- **No local Flutter verification during setup**: the setup environment had no Flutter/Dart/Android SDK and could not download them. `pub get`, `analyze`, `test`, APK build were not run there. First real verification = CI.
- **`android/` not generated** and **`pubspec.lock` not committed** yet — SF-001 follow-up (see `GETTING_STARTED.md` §4).
- **Firebase** not configured — SF-002 (needs owner authorization).
- **Team member ↔ role mapping** not provided — all Jira issues unassigned with labels `m1`–`m5`.
- **Branch protection** — see report; depends on GitHub plan for private repos.
- **Open decisions**: D-P02 … D-P07 in `DECISIONS.md`.

## Application features
None implemented. The app shows a placeholder screen with the tagline. All 41 Jira tasks are To Do.
