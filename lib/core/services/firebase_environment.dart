/// Which Firebase backend the app talks to (D-013, SF-002).
///
/// Pure Dart (no Flutter or Firebase imports) so the selection rules can be
/// unit-tested without a device.
enum FirebaseBackend {
  /// Local Firebase Emulator Suite (Auth + Firestore). Default for debug and
  /// profile runs; uses throw-away data only.
  emulator,

  /// Shared cloud project `studyflow-miu` (D-012). Release builds, or a dev
  /// run that asks for it explicitly with `--dart-define=FIREBASE_ENV=cloud`.
  cloud,
}

/// Resolved Firebase connection settings.
///
/// Build-time switches (`--dart-define`):
/// - `FIREBASE_ENV`: `emulator` or `cloud`. Empty = emulator in debug/profile,
///   cloud in release.
/// - `FIREBASE_EMULATOR_HOST`: host of the machine running the emulators.
///   Empty = `10.0.2.2` (the development machine as seen from the Android
///   Emulator). Use `127.0.0.1` on a physical device with `adb reverse`.
class FirebaseEnvironment {
  const FirebaseEnvironment._({
    required this.backend,
    required this.emulatorHost,
  });

  /// Host that the Android Emulator uses to reach the development machine.
  static const String androidEmulatorHost = '10.0.2.2';

  /// Ports from `firebase.json` (`emulators.auth.port`, `emulators.firestore.port`).
  static const int authEmulatorPort = 9099;
  static const int firestoreEmulatorPort = 8080;

  final FirebaseBackend backend;

  /// Host of the emulators; only meaningful when [usesEmulator] is true.
  final String emulatorHost;

  bool get usesEmulator => backend == FirebaseBackend.emulator;

  /// Applies the selection rules. Throws [ArgumentError] for an unknown
  /// `FIREBASE_ENV` value and [StateError] for an emulator release build, so a
  /// misconfiguration stops the app instead of silently using the cloud.
  static FirebaseEnvironment resolve({
    required bool isReleaseBuild,
    String envDefine = '',
    String emulatorHostDefine = '',
  }) {
    final env = envDefine.trim().toLowerCase();
    final FirebaseBackend backend;
    switch (env) {
      case '':
        backend = isReleaseBuild
            ? FirebaseBackend.cloud
            : FirebaseBackend.emulator;
      case 'emulator':
        backend = FirebaseBackend.emulator;
      case 'cloud':
        backend = FirebaseBackend.cloud;
      default:
        throw ArgumentError.value(
          envDefine,
          'FIREBASE_ENV',
          'must be "emulator" or "cloud"',
        );
    }

    if (isReleaseBuild && backend == FirebaseBackend.emulator) {
      throw StateError(
        'FIREBASE_ENV=emulator is not allowed in release builds: release '
        'APKs talk to the cloud project only (D-013).',
      );
    }

    final host = emulatorHostDefine.trim();
    return FirebaseEnvironment._(
      backend: backend,
      emulatorHost: host.isEmpty ? androidEmulatorHost : host,
    );
  }

  /// Reads the `--dart-define` values compiled into this build.
  static FirebaseEnvironment fromBuild({required bool isReleaseBuild}) {
    return resolve(
      isReleaseBuild: isReleaseBuild,
      envDefine: const String.fromEnvironment('FIREBASE_ENV'),
      emulatorHostDefine: const String.fromEnvironment(
        'FIREBASE_EMULATOR_HOST',
      ),
    );
  }

  @override
  String toString() => usesEmulator
      ? 'Firebase EMULATOR at $emulatorHost '
            '(auth :$authEmulatorPort, firestore :$firestoreEmulatorPort)'
      : 'Firebase CLOUD project (studyflow-miu)';
}
