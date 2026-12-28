# StudyFlow — Release checklist

Release candidate: `develop` 6e30500 plus SFP-44. Results: `TEST_RESULTS.md`, section SFP-44. Tick a line only when it has really been done.

## Before the merge to `develop`
- [x] SFP-38, SFP-40, SFP-41, SFP-42 and SFP-43 are Done and merged
- [x] CI on `develop` 6e30500 passed: [run 52357090622](https://github.com/Amr-Heibaa/studyflow/actions/runs/52357090622)
- [x] Format, analyze, host tests, rules tests, debug and release builds
- [x] All 22 Android test files; the one failure is explained and corrected
- [x] The release APK starts, in light and dark
- [x] No release-blocking defect known in the code
- [ ] Review by a second team member
- [ ] CI passed on the pull request, then on `develop`

## Before the merge to `main`
- [ ] Release pull request approved by a second team member, CI passed
- [ ] The files on the release branch are the same as on the approved `develop`

`main` has one squashed commit (#3), so a direct merge from `develop` conflicts. Its files are identical to `develop` 9d86beb, an ancestor of today's `develop`, so nothing exists only on `main`. The release branch starts at `develop` and records `main` as merged (`git merge -s ours origin/main`). Check before the merge: `git diff origin/develop <release branch>` prints nothing. Use a merge commit, not a squash, or the next release conflicts again.

## Before the demo (by hand)
- [ ] **Blocks a demo with the release APK until checked:** the rules in `firestore.rules` and the indexes are deployed to `studyflow-miu`. The last record in `STATUS.md` (2026-12-06) says that the cloud still refuses everything; no later deployment is recorded. With those rules nobody can register. See `GETTING_STARTED.md`, section 5
- [ ] Register, log in and save one task with the release APK
- [ ] A short run on a physical phone

## After the merge to `main`
- [ ] CI on `main` passed; stable commit: ____

## Known limits, not release-blocking
| Limit | Issue |
|---|---|
| A signed-in student cannot start the app without a connection. Drafts work offline once it is open | SFP-61 |
| Reminders can come late; Android chooses the moment | SFP-52, SFP-55 |
| A power loss right after a logout may bring a reminder back | SFP-57 |
| Back on some forms drops typed text without a question | SFP-60 |
| The release APK is signed with the debug key | SFP-45 |
| Work on tests and errors: Firebase CLI version, cloud protection in local tests, error reasons on Android, two timing-dependent tests | SFP-51, SFP-54, SFP-56, SFP-58, SFP-63 |
