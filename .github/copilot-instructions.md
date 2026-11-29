# StudyFlow — GitHub Copilot instructions

The canonical rules are in `/AGENTS.md`; read it first. Key points (summary only, AGENTS.md wins on any difference):

- Flutter/Dart, Android-first, Material 3, Riverpod 3, feature-first lightweight MVVM + repositories (`lib/features/<feature>/{data,domain,providers,presentation}`).
- Widgets never call Firestore; all data under `/users/{uid}`; shared models/enums only in `lib/models/`.
- `lib/features/planner/domain/` engine is pure Dart (no Flutter/Firebase imports), deterministic, injected clock.
- Study logging is idempotent and transactional; never mark tasks complete automatically.
- No secrets, no fake Firebase config, no out-of-scope features (see AGENTS.md list).
- Work only on the assigned Jira issue (`<KEY>-<n>` ↔ `SF-xxx`, see `docs/planning/JIRA_MAPPING.json`); branch `feature/<KEY>-<n>-slug`; PR to `develop`.
- Must pass: `dart format --output=none --set-exit-if-changed .`, `flutter analyze`, `flutter test`.
