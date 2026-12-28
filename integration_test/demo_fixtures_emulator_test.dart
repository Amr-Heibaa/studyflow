// SF-034 (SFP-38): the demo student is complete, stays inside its own account
// and can be removed again. Local emulators only:
//   flutter test integration_test/demo_fixtures_emulator_test.dart
// Keep one populated student for a demo (its address is printed):
//   ... --dart-define=KEEP_DEMO_STUDENT=true

library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firebase_environment.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';

import 'support/demo_fixtures.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late DemoFixtures fixtures;
  late FirebaseFirestore db;

  setUpAll(() async {
    TimeZoneBootstrap.initialize();
    final environment = await FirebaseBootstrap.initialize();
    expect(environment.usesEmulator, isTrue, reason: 'must never hit cloud');
    db = FirebaseFirestore.instance;
    fixtures = DemoFixtures(environment, auth: FirebaseAuth.instance, db: db);
  });
  tearDownAll(() => FirebaseAuth.instance.signOut());

  Future<int> count(String uid, String name) async =>
      (await db
              .collection('users/$uid/$name')
              .get(const GetOptions(source: Source.server)))
          .docs
          .length;

  test('refuses the cloud project', () {
    expect(
      () => DemoFixtures(
        FirebaseEnvironment.resolve(isReleaseBuild: false, envDefine: 'cloud'),
        auth: FirebaseAuth.instance,
        db: db,
      ),
      throwsStateError,
    );
  });

  test('two students are separate; deleting one keeps the other', () async {
    final a = await fixtures.createPopulated('Alpha');
    final b = await fixtures.createPopulated('Beta');
    expect(a.uid, isNot(b.uid));

    await fixtures.delete(a);
    await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: b.email,
      password: demoPassword,
    );
    expect(await count(b.uid, 'courses'), 2);
    expect(await count(b.uid, 'tasks'), 4);
    expect(await count(b.uid, 'studyLogs'), 2);
    expect(await count(b.uid, 'studySessions'), greaterThan(0));
    await fixtures.delete(b);
    // Two full students, one server round trip at a time: 19 s to over 30 s.
  }, timeout: const Timeout(Duration(minutes: 2)));

  if (const bool.fromEnvironment('KEEP_DEMO_STUDENT')) {
    test('leaves one populated student', () async {
      final student = await fixtures.createPopulated('Maya');
      debugPrint('DEMO_STUDENT ${student.email}');
    });
  }
}
