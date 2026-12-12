// SF-014 (SFP-18): FirebaseClassRepository against the local Firebase
// Emulator Suite. Synthetic accounts only; never runs against the cloud.

// Run (emulators started with `firebase emulators:start --only
// auth,firestore`, Android Emulator connected):
//   flutter test integration_test/timetable_emulator_test.dart

library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/calendar/data/firebase_class_repository.dart';
import 'package:studyflow/models/calendar_enums.dart';
import 'package:studyflow/models/timetable_class.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseAuthRepository auth;
  late FirebaseFirestore db;
  final run = DateTime.now().microsecondsSinceEpoch;
  var n = 0;
  final created = DateTime.utc(2026, 12, 10, 8, 30);
  final edited = DateTime.utc(2026, 12, 11, 9);

  setUpAll(() async {
    final env = await FirebaseBootstrap.initialize();
    expect(env.usesEmulator, isTrue, reason: 'must never hit the cloud');
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
  });

  tearDown(() => auth.logout());

  Future<String> newStudent() async {
    final user = await auth.register(
      fullName: 'Synthetic Student',
      email: 'sf014-$run-${n++}@example.test',
      password: 'Password1',
    );
    return user.uid;
  }

  DocumentReference<Map<String, dynamic>> userDoc(String uid) =>
      db.collection('users').doc(uid);

  Future<int> inputRevision(String uid) async =>
      (await userDoc(uid)
                  .collection('plannerState')
                  .doc('current')
                  .get(const GetOptions(source: Source.server)))
              .data()!['inputRevision']
          as int;

  TimetableClass lecture(
    String id, {
    int day = DateTime.monday,
    int start = 600,
    int end = 690,
    String? location = 'Room 204',
  }) => TimetableClass(
    id: id,
    courseId: 'course-a',
    type: TimetableClassType.lecture,
    dayOfWeek: day,
    startMinute: start,
    endMinute: end,
    location: location,
    // The repository restamps both.
    createdAt: DateTime.utc(2000),
    updatedAt: DateTime.utc(2000),
  );

  test('add, update and delete round-trip and each bump inputRevision '
      'once', () async {
    final uid = await newStudent();
    final repo = FirebaseClassRepository(
      firestore: db,
      uid: uid,
      clock: FixedClock(created),
    );
    expect(await repo.watchClasses().first, isEmpty);
    expect(await inputRevision(uid), 0);

    await repo.add(lecture('k-wed', day: DateTime.wednesday, start: 540));
    await repo.add(lecture('k-mon', location: null));
    expect(await inputRevision(uid), 2);

    final raw =
        (await userDoc(uid)
                .collection('classes')
                .doc('k-mon')
                .get(const GetOptions(source: Source.server)))
            .data()!;
    expect(raw['type'], 'lecture');
    expect(raw['dayOfWeek'], 1);
    expect(raw.containsKey('location'), isTrue);
    expect(raw['location'], isNull);
    expect(raw['createdAt'], isA<Timestamp>());

    var read = await repo.watchClasses().first;
    expect([for (final c in read) c.id], ['k-mon', 'k-wed']);
    expect(read.first.createdAt, created);
    expect(read.first.updatedAt, created);

    final later = FirebaseClassRepository(
      firestore: db,
      uid: uid,
      clock: FixedClock(edited),
    );
    await later.update(
      read.first.copyWith(
        dayOfWeek: DateTime.thursday,
        type: TimetableClassType.lab,
        location: 'Lab 3',
      ),
    );
    expect(await inputRevision(uid), 3);
    read = await repo.watchClasses().first;
    final moved = read.firstWhere((c) => c.id == 'k-mon');
    expect(moved.dayOfWeek, DateTime.thursday);
    expect(moved.type, TimetableClassType.lab);
    expect(moved.location, 'Lab 3');
    expect(moved.createdAt, created, reason: 'createdAt never rewritten');
    expect(moved.updatedAt, edited);
    expect([for (final c in read) c.id], ['k-wed', 'k-mon']);

    await repo.delete('k-wed');
    expect(await inputRevision(uid), 4);
    await repo.delete('k-wed'); // already gone: no change
    expect(await inputRevision(uid), 4);
    // A transaction reaches the local cache only after the server confirms,
    // so wait for the listening stream to drop the class.
    final remaining = await repo
        .watchClasses()
        .firstWhere((classes) => classes.length == 1)
        .timeout(const Duration(seconds: 10));
    expect([for (final c in remaining) c.id], ['k-mon']);
  });

  test('updating a deleted class fails and changes nothing', () async {
    final uid = await newStudent();
    final repo = FirebaseClassRepository(
      firestore: db,
      uid: uid,
      clock: FixedClock(created),
    );
    await expectLater(
      repo.update(lecture('missing')),
      throwsA(isA<FirebaseException>()),
    );
    expect(await inputRevision(uid), 0);
  });

  test("another student's classes are not readable", () async {
    final owner = await newStudent();
    await FirebaseClassRepository(
      firestore: db,
      uid: owner,
      clock: FixedClock(created),
    ).add(lecture('private'));
    await auth.logout();

    await newStudent();
    await expectLater(
      userDoc(owner)
          .collection('classes')
          .get(const GetOptions(source: Source.server)),
      throwsA(isA<FirebaseException>()),
    );
  });
}
