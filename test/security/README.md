# Firestore security tests

Run from test/security/ with npm ci and npm test. Use the locked Firebase
SDK's supported Node version (>=24.12.0). Tests use only the local Firestore
Emulator and demo-studyflow, never production. Do not stop an unrelated
process or use a running emulator containing manual QA data: the suite clears
the demo project before each test.

## SFP-39 PR B (following behavior-preserving PR A #49)

The current suite always loads the repository's firestore.rules. PR A's
alternate-rule override and arbitrary positive owner writes are retired;
the historical equivalence suite remains in PR #49. Owner reads/lists and
signed-out/cross-owner refusals are tested on all nine collections. Valid
course/task lifecycle operations, malformed payloads, course references,
atomic rollback, terminal deletion, completed tasks, revision transitions,
settings/timezone/calendar fences, multi-session acceptance and compatible
logging are exercised with normal authenticated clients. Privileged seeds are
limited to test setup.

For an isolated already-running Firestore emulator on a different port
(e.g. 8187), run:

PowerShell:
    $env:FIRESTORE_EMULATOR_HOST = '127.0.0.1:8187'
    npm run test:only

Bash:
    FIRESTORE_EMULATOR_HOST=127.0.0.1:8187 npm run test:only

See the D-021 amendment and DATABASE_DESIGN.md for the approved standalone
revision limitation and D-053 combined boundary. No production deploy, no
test-mode rules.

SFP-59 (#58) is now in develop. Both rules suites run sequentially against the
combined rules. Study-log tests use canonical fixtures and test the D-053 marker.

Review v3: 60 accepted sessions, pinned retention, completed history, rollback
of a wrong revision and an atomic 118-write replacement are exercised. Each
plan operation reads the same planner state before and after once. The emulator
cannot prove production access-call caching. The isolated cloud verification is
an explicit release gate; do not use the application Firebase project, admin
SDK writes as evidence, or live student data. No cost-bearing resource is
allowed. Both rule suites must pass and CI must run the npm wrapper.
