import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/services/firebase_environment.dart';

void main() {
  group('FirebaseEnvironment.resolve (SF-002, D-013)', () {
    test('debug build without defines uses the emulator at 10.0.2.2', () {
      final env = FirebaseEnvironment.resolve(isReleaseBuild: false);

      expect(env.backend, FirebaseBackend.emulator);
      expect(env.usesEmulator, isTrue);
      expect(env.emulatorHost, '10.0.2.2');
    });

    test('release build without defines uses the cloud project', () {
      final env = FirebaseEnvironment.resolve(isReleaseBuild: true);

      expect(env.backend, FirebaseBackend.cloud);
      expect(env.usesEmulator, isFalse);
    });

    test('debug build reaches the cloud only when asked explicitly', () {
      final env = FirebaseEnvironment.resolve(
        isReleaseBuild: false,
        envDefine: 'cloud',
      );

      expect(env.backend, FirebaseBackend.cloud);
    });

    test('FIREBASE_ENV is case- and whitespace-insensitive', () {
      final env = FirebaseEnvironment.resolve(
        isReleaseBuild: false,
        envDefine: '  Emulator ',
      );

      expect(env.backend, FirebaseBackend.emulator);
    });

    test('emulator host can be overridden (physical device + adb reverse)', () {
      final env = FirebaseEnvironment.resolve(
        isReleaseBuild: false,
        emulatorHostDefine: '127.0.0.1',
      );

      expect(env.emulatorHost, '127.0.0.1');
    });

    test('unknown FIREBASE_ENV fails instead of guessing a backend', () {
      expect(
        () => FirebaseEnvironment.resolve(
          isReleaseBuild: false,
          envDefine: 'production',
        ),
        throwsArgumentError,
      );
    });

    test('release build refuses the emulator', () {
      expect(
        () => FirebaseEnvironment.resolve(
          isReleaseBuild: true,
          envDefine: 'emulator',
        ),
        throwsStateError,
      );
    });

    test('ports match firebase.json', () {
      expect(FirebaseEnvironment.authEmulatorPort, 9099);
      expect(FirebaseEnvironment.firestoreEmulatorPort, 8080);
    });
  });
}
