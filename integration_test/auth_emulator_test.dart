// SF-009 (SFP-13): FirebaseAuthRepository against the local Firebase
// Emulator Suite. Synthetic accounts only; never runs against the cloud.

// Run (emulators started with `firebase emulators:start --only
// auth,firestore`, Android Emulator connected):
//   flutter test integration_test/auth_emulator_test.dart

library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';

import 'support/emulator_fixture_batch.dart';

const _academicCollections = [
  'courses',
  'tasks',
  'classes',
  'availability',
  'availabilityOverrides',
  'studySessions',
  'studyLogs',
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseAuthRepository repo;
  late FirebaseFirestore db;
  final run = DateTime.now().microsecondsSinceEpoch;
  var n = 0;
  String email() => 'sf009-$run-${n++}@example.test';
  const password = 'Password1';

  setUpAll(() async {
    final env = await FirebaseBootstrap.initialize();
    expect(env.usesEmulator, isTrue, reason: 'must never hit the cloud');
    db = FirebaseFirestore.instance;
    repo = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
  });

  tearDown(() => repo.logout());

  DocumentReference<Map<String, dynamic>> userDoc(String uid) =>
      db.collection('users').doc(uid);

  test(
    'registration creates profile, settings and planner state only',
    () async {
      final user = await repo.register(
        fullName: 'Synthetic Student',
        email: email(),
        password: password,
      );

      final profile = (await userDoc(user.uid).get()).data()!;
      expect(profile['fullName'], 'Synthetic Student');
      expect(profile['email'], user.email);
      expect(profile['onboardingCompleted'], isFalse);
      expect(profile['createdAt'], isA<Timestamp>());
      expect(profile.containsKey('password'), isFalse);

      final settings = (await userDoc(
        user.uid,
      ).collection('settings').doc('main').get()).data()!;
      expect(settings['sessionMinutes'], 50);
      expect(settings['breakMinutes'], 10);
      expect(settings['dailyLimitMinutes'], 240);
      expect(settings['theme'], 'system');

      final planner = (await userDoc(
        user.uid,
      ).collection('plannerState').doc('current').get()).data()!;
      expect(planner['inputRevision'], 0);
      expect(planner['planRevision'], 0);
      expect(planner['generatedFromInputRevision'], 0);

      // A new account starts empty.
      for (final c in _academicCollections) {
        final snap = await userDoc(user.uid).collection(c).limit(1).get();
        expect(snap.docs, isEmpty, reason: c);
      }
    },
  );

  test('account setup is retry-safe and never overwrites', () async {
    final user = await repo.register(
      fullName: 'Retry Student',
      email: email(),
      password: password,
    );
    final ref = userDoc(user.uid);
    final created = (await ref.get()).data()!['createdAt'];

    // Student data changed after registration must survive a re-run.
    await ref.update({'fullName': 'Edited Name'});
    // Simulate an interrupted registration: one document is missing.
    await deleteFixture(ref.collection('plannerState').doc('current'));

    await Future.wait([
      repo.ensureAccountInitialized(user),
      repo.ensureAccountInitialized(user),
    ]);
    await repo.ensureAccountInitialized(user);

    final profile = (await ref.get()).data()!;
    expect(profile['fullName'], 'Edited Name');
    expect(profile['createdAt'], created);
    final planner = await ref.collection('plannerState').doc('current').get();
    expect(planner.exists, isTrue);
    expect(planner.data()!['inputRevision'], 0);
  });

  test('duplicate registration is rejected with a safe error', () async {
    final address = email();
    await repo.register(fullName: 'A', email: address, password: password);
    await repo.logout();
    await expectLater(
      repo.register(fullName: 'B', email: address, password: password),
      throwsA(
        isA<AuthException>().having(
          (e) => e.code,
          'code',
          AuthErrorCode.emailAlreadyInUse,
        ),
      ),
    );
  });

  test('login, invalid credentials and logout', () async {
    final address = email();
    final registered = await repo.register(
      fullName: 'Login Student',
      email: address,
      password: password,
    );
    await repo.logout();
    expect(await repo.watchAuthState().first, isNull);

    final invalid = isA<AuthException>().having(
      (e) => e.code,
      'code',
      AuthErrorCode.invalidCredentials,
    );
    await expectLater(
      repo.login(email: address, password: 'Wrong1234'),
      throwsA(invalid),
    );
    await expectLater(
      repo.login(email: 'nobody-$run@example.test', password: password),
      throwsA(invalid),
    );

    final user = await repo.login(email: address, password: password);
    expect(user.uid, registered.uid);
    expect((await repo.watchAuthState().first)?.uid, registered.uid);

    await repo.logout();
    expect(await repo.watchAuthState().first, isNull);
  });

  test('switching accounts: user B cannot read user A data', () async {
    final a = await repo.register(
      fullName: 'Student A',
      email: email(),
      password: password,
    );
    await repo.logout();
    final b = await repo.register(
      fullName: 'Student B',
      email: email(),
      password: password,
    );
    expect(b.uid, isNot(a.uid));
    expect((await userDoc(b.uid).get()).data()!['fullName'], 'Student B');

    await expectLater(
      userDoc(a.uid).get(const GetOptions(source: Source.server)),
      throwsA(
        isA<FirebaseException>().having(
          (e) => e.code,
          'code',
          'permission-denied',
        ),
      ),
    );
    await expectLater(
      userDoc(a.uid).collection('settings').doc('main').set({'x': 1}),
      throwsA(isA<FirebaseException>()),
    );
  });
}
