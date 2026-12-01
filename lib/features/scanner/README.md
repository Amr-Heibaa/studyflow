# feature: scanner

Camera/gallery, on-device English ML Kit OCR, Dart single-task parser, review (FR-07; S19-S20).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (key — owner — title)

- SFP-10 (SF-006) — M5 George Bassem — Verify Android OCR and define study log contract
- SFP-24 (SF-020) — M5 George Bassem — Implement English image capture and on-device OCR
- SFP-25 (SF-021) — M5 George Bassem — Implement Dart single-task parsing and editable review
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project STF.
