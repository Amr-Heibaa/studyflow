# feature: scanner

Camera/gallery, on-device English ML Kit OCR, Dart single-task parser, review (FR-07; S19-S20).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Jira tasks touching this folder (stable ID — role — title)

- SF-006 — M5 (OCR & Study Tracking) — Verify Android OCR and define study log contract
- SF-020 — M5 (OCR & Study Tracking) — Implement English image capture and on-device OCR
- SF-021 — M5 (OCR & Study Tracking) — Implement Dart single-task parsing and editable review
- SF-034 — M1 (Team Lead / Core & Auth) — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and the Jira project (key pending).
