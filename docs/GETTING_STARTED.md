# Getting started

## 1. Access
- GitHub: private repo `Amr-Heibaa/studyflow`. Ask the team lead to add your GitHub account as a collaborator (invitations go only to confirmed team members).
- Jira: **new dedicated Jira site — pending setup by the team lead**. Site URL and project key will be recorded in `docs/planning/JIRA_MAPPING.json`. Ask the team lead for access.
- Never paste passwords, tokens or keys into chat, Jira, commits or AI prompts.

## 2. Toolchain versions
| Tool | Version | Status |
|---|---|---|
| Flutter | stable **3.50.1** | verified in CI on 2026-11-29 (`flutter --version`) and pinned in `ci.yml` |
| Dart | 3.14.0 (bundled with Flutter 3.50.1) | `pubspec.yaml`: `sdk: ^3.14.0` |
| JDK | 17 (Temurin recommended) | used for Android builds |
| Android SDK | via Android Studio (platform + build-tools that `flutter doctor` asks for) | |
| Android application ID | `edu.miu.studyflow` | D-S03 |
| Firebase CLI / FlutterFire CLI | latest, installed by SF-002 owner first | only for SF-002 onward |

> Setup note (2026-11-29): the repository was prepared in an environment **without** Flutter/Android SDK access, so `flutter pub get`, `flutter analyze`, `flutter test` and an APK build were **not** run locally during setup. CI is the first real verification; see `STATUS.md`.

## 3. Install
### Windows
1. Install Git for Windows and Android Studio.
2. Install Flutter (stable): follow https://docs.flutter.dev/get-started/install/windows/mobile , add `flutter\bin` to `PATH`.
3. In Android Studio → SDK Manager: install Android SDK Platform, Build-Tools, Command-line Tools; create an emulator (Pixel, recent API).
4. `flutter doctor --android-licenses` then `flutter doctor -v`.
### macOS
1. `xcode-select --install`; install Android Studio.
2. Install Flutter: https://docs.flutter.dev/get-started/install/macos/mobile-android (or `brew install --cask flutter`).
3. Same Android Studio SDK/emulator steps; `flutter doctor --android-licenses`; `flutter doctor -v`.
### Linux
1. Install Git, curl, unzip, Android Studio.
2. Install Flutter: https://docs.flutter.dev/get-started/install/linux/android ; add to `PATH`.
3. Same SDK/emulator steps; `flutter doctor --android-licenses`; `flutter doctor -v`.

Use the same Flutter version as CI: `flutter --version` must show 3.50.1 stable (`flutter downgrade`/`flutter upgrade` or FVM to match).

> Material import: since Flutter 3.47 widgets come from `package:material_ui/material_ui.dart` (dependency `material_ui`), **not** `package:flutter/material.dart` — the old import fails `flutter analyze`.

## 4. Clone and run
```bash
git clone https://github.com/Amr-Heibaa/studyflow.git
cd studyflow
git checkout develop
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

### One-time Android platform generation (SF-001 follow-up, M1 only)
The `android/` folder could not be generated during setup (no Flutter SDK in that environment). The SF-001 owner runs **once**, on a branch `feature/<KEY>-<n>-android-platform` (use SF-001's Jira key):
```bash
flutter create --platforms=android --org edu.miu --project-name studyflow .
git status          # should add android/ and .metadata only; existing lib/ and test/ files are kept
flutter build apk --debug
flutter run          # on an emulator or device
```
Confirm `android/app/build.gradle(.kts)` has `applicationId = "edu.miu.studyflow"`, commit `android/`, `.metadata` and `pubspec.lock`, open a PR. Everyone else pulls `develop` afterwards. CI then starts building the debug APK automatically.

## 5. Firebase (from SF-002 onward)
- SF-002 owner creates/configures the Firebase project **only with team-lead authorization**, enables Email/Password auth, and documents the exact FlutterFire steps here.
- Local development and tests use the **Firebase Emulator Suite** (`firebase emulators:start --only auth,firestore`). Do not use production data for tests.
- Never commit service-account keys, `.env` files or tokens. Committing native config (`google-services.json` / `firebase_options.dart`) depends on decision D-P02.

## 6. Daily workflow
```bash
git checkout develop && git pull
git checkout -b feature/<KEY>-<n>-short-slug
# …work only on that issue…
dart format . && flutter analyze && flutter test
git commit -m "<KEY>-<n>: short description"
git push -u origin feature/<KEY>-<n>-short-slug
# open PR to develop using the template
```
See `AI_TASK_WORKFLOW.md` for the full checklist.

## 7. Troubleshooting
| Symptom | Fix |
|---|---|
| `flutter doctor` reports Android licenses | `flutter doctor --android-licenses` |
| CI format step fails | run `dart format .` locally and commit |
| Version solving failed on `pub get` | make sure your Flutter is 3.50.1; do not edit `pubspec.lock` by hand |
| `'package:flutter/material.dart' is deprecated` in analyze | import `package:material_ui/material_ui.dart` instead (or run `dart fix --apply --code=migrate_design_widgets`) |
| Gradle/JDK mismatch | use JDK 17; `flutter config --jdk-dir <path>` |
| Emulator very slow | enable hardware acceleration (HAXM/Hyper-V/KVM), use an x86_64 image |
| Firebase "no app configured" | expected until SF-002 is merged |
