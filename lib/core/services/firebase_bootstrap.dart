import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../firebase_options.dart';
import 'firebase_environment.dart';

/// Starts Firebase before `runApp` (SF-002, D-013).
///
/// In emulator mode Auth and Firestore are pointed at the Emulator Suite
/// before anything else touches them. There is no fallback: if the emulators
/// are not running, Firebase calls fail with a network error instead of
/// silently reaching the cloud project.
abstract final class FirebaseBootstrap {
  static Future<FirebaseEnvironment> initialize({
    bool isReleaseBuild = kReleaseMode,
  }) async {
    final environment = FirebaseEnvironment.fromBuild(
      isReleaseBuild: isReleaseBuild,
    );

    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    if (environment.usesEmulator) {
      await FirebaseAuth.instance.useAuthEmulator(
        environment.emulatorHost,
        FirebaseEnvironment.authEmulatorPort,
      );
      FirebaseFirestore.instance.useFirestoreEmulator(
        environment.emulatorHost,
        FirebaseEnvironment.firestoreEmulatorPort,
      );
    }

    debugPrint('StudyFlow: $environment');
    return environment;
  }
}

/// The backend chosen at startup. `main.dart` overrides it with the value
/// returned by [FirebaseBootstrap.initialize]; tests override it as needed.
final firebaseEnvironmentProvider = Provider<FirebaseEnvironment>(
  (ref) => throw UnimplementedError(
    'firebaseEnvironmentProvider must be overridden in main.dart',
  ),
);

/// Firebase Auth instance for repositories (never used directly by widgets).
final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);

/// Firestore instance for repositories (never used directly by widgets).
final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);
