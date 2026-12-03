# Getting started

## 1. Access
- GitHub: public repo `Amr-Heibaa/studyflow`. Ask the team lead to add your GitHub account as a collaborator (invitations go only to confirmed team members).
- Jira: space **SFP** (“StudyFlow - Mobile Project”) on `https://miuegypt-team-jc11ixpq.atlassian.net`. Ask the team lead for access.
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

> Setup note (2026-11-29): the repository was prepared in an environment **without** Flutter/Android SDK access. First local verification (SFP-5, 2026-12-03, Windows 11): `pub get`, format, analyze, test, `flutter build apk --debug` and an emulator launch all succeeded with Flutter 3.50.1 — details in `STATUS.md`.
>
> Already have another Flutter version for other projects? Extract the official 3.50.1 archive (https://docs.flutter.dev/install/archive) into its own folder (e.g. `C:\dev\flutter-3.50.1`) and call that folder's `bin\flutter` for StudyFlow, or point your IDE's Flutter SDK path at it. `flutter doctor` will warn that `flutter` on `PATH` is a different SDK; that is expected.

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

### Run on Android
`android/` is committed (generated once in SFP-5 with `flutter create --platforms=android --org edu.miu --project-name studyflow .`; do **not** re-run it). Start an emulator or connect a device, then:
```bash
flutter devices
flutter run          # or: flutter build apk --debug
```
The first Gradle build downloads Gradle/AGP/NDK and can take 10+ minutes. Application ID is `edu.miu.studyflow` (`android/app/build.gradle.kts`). `android/local.properties` is machine-specific and ignored by git.

## 5. Firebase (from SF-002 onward)
- SF-002 owner creates/configures the Firebase project **only with team-lead authorization**, enables Email/Password auth, and documents the exact FlutterFire steps here.
- Local development and tests use the **Firebase Emulator Suite** (`firebase emulators:start --only auth,firestore`). Do not use production data for tests.
- Never commit service-account keys, `.env` files or tokens. Committing native config (`google-services.json` / `firebase_options.dart`) depends on decision D-P02.

## 6. Daily workflow
```bash
git checkout develop && git pull
git checkout -b feature/SFP-<n>-short-slug
# …work only on that issue…
dart format . && flutter analyze && flutter test
git commit -m "SFP-<n>: short description"
git push -u origin feature/SFP-<n>-short-slug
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
