# Firestore security tests

Run from `test/security/` with `npm ci` and `npm test`. The test files share
one emulator and clear it before each test, so they run one at a time
(`--test-concurrency=1`). `study_log_rules.test.js` covers the study-log
contract of SFP-59 (D-053). The locked
Firebase testing SDK currently declares Node >=24.12.0; use a compatible
Node version. The command uses only the local Firestore Emulator and the
`demo-studyflow` project, never production. Stop any existing emulator on
port 8080 first (do not stop an unrelated process).

## SFP-39 / SFP-59 shared baseline (PR A)

PR A splits the SF-002 owner-only wildcard into the nine existing explicit
collection matches. It deliberately changes no grants, document shapes or
application contracts. The owner can still create arbitrary payloads and
hard-delete documents in the nine subcollections at this intermediate stage.
SFP-39 and SFP-59 must replace the relevant legacy assertions with validated
positive/negative operations before the combined release gate. In particular,
this intermediate state does not enforce study-log immutability or planner
revision integrity. Do not deploy it as a security hardening fix.

To compare the same expanded rules suite against the pre-split and current
rules without changing tracked files, run from the repository root in
PowerShell (PR A base `1b1a0a9`):

```powershell
$baseline = Join-Path $env:TEMP 'SFP-39-pre-split.rules'
git show 1b1a0a9:firestore.rules | Set-Content -Encoding ascii $baseline
Push-Location test/security
npm ci
try {
  $env:STUDYFLOW_TEST_RULES_PATH = $baseline
  npm test
  if ($LASTEXITCODE -ne 0) { throw 'Pre-split rules tests failed' }
  Remove-Item Env:STUDYFLOW_TEST_RULES_PATH
  npm test
  if ($LASTEXITCODE -ne 0) { throw 'Split rules tests failed' }
} finally {
  Remove-Item Env:STUDYFLOW_TEST_RULES_PATH -ErrorAction SilentlyContinue
  Pop-Location
}
```

The optional path is consumed only by the emulator test harness; the normal
suite loads the checked-in `firestore.rules`. Each of the nine collections is
covered for owner create/read/list/update/delete, signed-out and foreign-user
refusals, and deny-by-default for unknown or more deeply nested paths.
