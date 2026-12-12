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
| JDK | **21** (Temurin 21 LTS recommended) | One JDK for Flutter/Gradle debug and release builds, the Firebase Emulator and the Android CI job (D-031). Point Flutter at it with `flutter config --jdk-dir <path-to-jdk-21>`. Java/Kotlin bytecode targets stay **17** (`android/app/build.gradle.kts`) |
| Android SDK | via Android Studio (platform + build-tools that `flutter doctor` asks for) | |
| Android application ID | `edu.miu.studyflow` | D-S03 |
| Node.js | 20 or newer (LTS) | only for the Firebase CLI and the rules tests |
| Firebase CLI | `firebase-tools` 15.x (verified 15.38.1) | `npm install -g firebase-tools` |
| FlutterFire CLI | 1.5.x (verified 1.5.0) | only to regenerate the Firebase client config |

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

## 5. Firebase (SF-002)
The cloud project is **`studyflow-miu`** (D-012). Its client config is committed (D-016): `lib/firebase_options.dart`, `android/app/google-services.json`, `firebase.json`, `.firebaserc`, `firestore.rules`, `firestore.indexes.json`. A fresh clone needs **no** `flutterfire configure`.

**Never commit** service-account JSON, private keys, OAuth secrets, tokens, keystores or Firebase CLI credentials. Use only emulator test data, never real student data.

### 5.1 Which backend the app uses
`lib/core/services/firebase_environment.dart` decides at startup and logs it (`StudyFlow: Firebase EMULATOR at …` or `… CLOUD project`):

| Run | Backend |
|---|---|
| `flutter run` (debug/profile), no defines | **Emulator** at `10.0.2.2` (the development machine, seen from the Android Emulator) |
| `flutter run --dart-define=FIREBASE_ENV=cloud` | cloud project `studyflow-miu` (explicit opt-in only) |
| release build | cloud project; `FIREBASE_ENV=emulator` is refused |
| physical device over USB | `adb reverse tcp:9099 tcp:9099` and `adb reverse tcp:8080 tcp:8080`, then `flutter run --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1` |

The host is used exactly as given: `firebase_bootstrap.dart` passes `automaticHostMapping: false` to `useAuthEmulator`/`useFirestoreEmulator`, so FlutterFire no longer rewrites `127.0.0.1`/`localhost` to `10.0.2.2` on Android (`10.0.2.2` exists only inside the Android Emulator, so that rewrite broke the `adb reverse` route). On a physical device, keep the two `adb reverse` rules active for the whole session (re-run them after reconnecting the cable; check with `adb reverse --list`) and look for `StudyFlow: Firebase EMULATOR at 127.0.0.1 …` in the log.

There is **no silent fallback**: if the emulators are not running, Firebase calls fail with a network error instead of reaching the cloud. Debug builds allow plain HTTP only to `10.0.2.2`, `127.0.0.1` and `localhost` (`android/app/src/debug/res/xml/network_security_config.xml`); release builds keep Android's HTTPS-only default.

### 5.2 One-time setup
```powershell
npm install -g firebase-tools
firebase --version          # 15.x
firebase login              # your university Google account
firebase projects:list      # must show studyflow-miu
```
Console access is managed by the team lead (D-017). FlutterFire CLI is only needed to regenerate the client config (`dart pub global activate flutterfire_cli`, then `flutterfire configure --project=studyflow-miu --platforms=android` and pick the existing `edu.miu.studyflow` app).

### 5.3 Start the emulators
The Firebase CLI uses the `java` on `PATH` / `JAVA_HOME`, which must be the JDK 21 from section 2 (D-031). If your global `JAVA_HOME` still points at an older JDK, set it for the emulator terminal:
```powershell
# Windows PowerShell — affects this window only
$env:JAVA_HOME = "C:\path\to\jdk-21"
$env:Path = "$env:JAVA_HOME\bin;" + $env:Path
java -version               # must show 21
firebase emulators:start --only auth,firestore
```
```bash
# macOS / Linux — this shell only
export JAVA_HOME=/path/to/jdk-21 && export PATH="$JAVA_HOME/bin:$PATH"
firebase emulators:start --only auth,firestore
```
Ports (from `firebase.json`): Auth `9099`, Firestore `8080`, Emulator UI http://127.0.0.1:4000. Then run the app from another terminal with `flutter run`. Emulator data is thrown away when the emulators stop.

### 5.4 Firestore rules tests
`firestore.rules` is deny-by-default and owner-only under `/users/{uid}`; the tests are in `test/security/` (Node, `@firebase/rules-unit-testing`). In a shell with JDK 21 (section 5.3):
```powershell
cd test/security
npm ci                      # first time
npm test                    # starts the Firestore emulator, runs the tests, stops it
```
They use the local-only project `demo-studyflow`, so they can never reach the cloud. They are not part of `flutter test` or CI yet; if they are added to CI, that job uses JDK 21 like the Android job.

### 5.5 Deploying rules and indexes
Only after the PR is reviewed and merged, by the SF-002 owner or the lead:
```powershell
firebase deploy --only firestore:rules,firestore:indexes --project studyflow-miu
```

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
| Gradle/JDK mismatch | use JDK 21; `flutter config --jdk-dir <path-to-jdk-21>`, then `flutter doctor -v` shows it under "Java binary at" |
| Windows: Android debug build fails with a Kotlin incremental-cache error while the repo and the pub cache are on different drives (e.g. repo on `E:`, default pub cache on `C:`) | Put the pub cache on the same drive as the repo: set the user environment variable `PUB_CACHE` (e.g. `E:\FlutterPubCache`), open a new terminal, run `flutter pub get`, then `flutter clean` and rebuild. Verified on the lead's machine (SFP-12) |
| Release build fails at `lintVitalAnalyzeRelease` with `NoSuchMethodError … List.removeLast()` | Gradle is running on JDK 17; switch Flutter to JDK 21 (D-031). Do not disable lint |
| Emulator very slow | enable hardware acceleration (HAXM/Hyper-V/KVM), use an x86_64 image |
| `firebase-tools no longer supports Java version before 21` | point `JAVA_HOME`/`PATH` at JDK 21 (section 5.3) |
| App can't reach the emulators (network error) | start them first (`firebase emulators:start --only auth,firestore`); on a physical device use `adb reverse` + `FIREBASE_EMULATOR_HOST=127.0.0.1` |
| Physical device: the log says `Mapping … Emulator host "127.0.0.1" to "10.0.2.2"` | your branch predates the host-mapping fix; update from `develop`. `10.0.2.2` only works inside the Android Emulator |
| `Cleartext HTTP traffic … not permitted` | you are running a release build against the emulator; use `flutter run` (debug) |
| `ArgumentError: FIREBASE_ENV` at startup | the value must be `emulator` or `cloud` |
