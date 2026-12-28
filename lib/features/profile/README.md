# feature: profile

Profile view/edit, own data only (FR-01; S24).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (key — owner — title)

- SFP-14 (SF-010) — M3 Abdelrahman Selim — Implement profile and first-time setup flow
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.

## SF-010 profile (SFP-14)
- `data/firebase_student_repository.dart` — `users/{uid}`: `updateProfile` writes only `fullName`, `university` (explicit null when cleared), `timeZone`, `onboardingCompleted` and `updatedAt` in one transaction; `email`/`createdAt` are never rewritten; a time-zone change bumps `plannerState/current.inputRevision`; another UID is rejected before any write.
- `providers/profile_providers.dart` — `studentRepositoryProvider` (watches `currentUidProvider`), `studentProfileProvider` (SFP-48: one account's stream is `studentProfileOf`; invalidate that to retry), `ProfileController`.
- `presentation/screens/profile_screen.dart` — S24: details, edit (name, university, IANA time zone, only one the app can convert, D-057; email read-only), log out (pops back to the root first). `presentation/widgets/profile_button.dart` — app-bar avatar that opens S24. The app-bar settings icon opens S25 (SF-023); both screens log out through `confirmLogOut` (`lib/features/auth/presentation/widgets/log_out.dart`).
