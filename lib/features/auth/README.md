# feature: auth

Email/password register, login, logout, auth state (FR-01; S01-S03).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## What is here (SF-009)
| Path | Contents |
|---|---|
| `domain/auth_user.dart` | `AuthUser` (uid, email), `AuthErrorCode` + `AuthException` (safe messages only; wrong email and wrong password share one message) |
| `domain/auth_validators.dart` | Name/email/password rules (register: 8+ chars, a number, a capital letter; login: presence only) |
| `data/auth_repository.dart` | `AuthRepository`: `watchAuthState`, `register`, `login`, `logout`, `ensureAccountInitialized` |
| `data/firebase_auth_repository.dart` | Firebase implementation; error-code mapping |
| `data/initial_account_documents.dart` | The three documents a new account starts with (profile, default settings, `plannerState/current` at 0). No academic data |
| `providers/auth_providers.dart` | `authRepositoryProvider`, `authStateProvider`, `currentUidProvider` (user-scoping rule), `accountSetupProvider`, `authControllerProvider` |
| `presentation/` | `AuthFlowScreen` (Login S02 ⇄ Register S03, swapped in place), shared auth form widgets, `SignOutButton` |

Account setup is idempotent: one transaction creates only the missing documents, so it is safe to retry and runs on every sign-in (D-P13). Tests: `test/auth/` (fake: `test/auth/fake_auth_repository.dart`), emulator: `integration_test/auth_emulator_test.dart`.

## Jira tasks touching this folder (key — owner — title)

- SFP-13 (SF-009) — M1 Amr Heiba — Implement email registration, login and logout
- SFP-14 (SF-010) — M3 Abdelrahman Selim — Implement profile and first-time setup flow
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
