// SF-010 (SFP-14): FirebaseStudentRepository against the local Firebase
// Emulator Suite. Synthetic accounts only; never runs against the cloud.

// Run (emulators started with `firebase emulators:start --only
// auth,firestore`, Android Emulator connected):
//   flutter test integration_test/profile_emulator_test.dart

library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firestore_date_codec.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/profile/data/firebase_student_repository.dart';
import 'package:studyflow/models/student_profile.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseAuthRepository auth;
  late FirebaseFirestore db;
  final run = DateTime.now().microsecondsSinceEpoch;
  var n = 0;

  setUpAll(() async {
    final env = await FirebaseBootstrap.initialize();
    expect(env.usesEmulator, isTrue, reason: 'must never hit the cloud');
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
  });

  tearDown(() => auth.logout());

  /// Registers a synthetic student (account setup creates the profile with
  /// `onboardingCompleted == false` and plannerState at revision 0).
  Future<String> newStudent() async {
    final user = await auth.register(
      fullName: 'Synthetic Student',
      email: 'sf010-$run-${n++}@example.test',
      password: 'Password1',
    );
    return user.uid;
  }

  DocumentReference<Map<String, dynamic>> userDoc(String uid) =>
      db.collection('users').doc(uid);

  Future<int> inputRevision(String uid) async =>
      (await userDoc(uid).collection('plannerState').doc('current').get())
              .data()!['inputRevision']
          as int;

  /// Latest server value (transactions reach the local cache only after the
  /// server confirms them).
  Future<StudentProfile> serverProfile(String uid) async {
    final snap = await userDoc(uid)
        .get(const GetOptions(source: Source.server));
    return StudentProfile.fromMap(
      uid: uid,
      map: snap.data()!,
      dateCodec: firestoreDateCodec,
    );
  }

  test(
    'new profile, edits, onboarding completion and revision bumps',
    () async {
      final uid = await newStudent();
      final repo = FirebaseStudentRepository(firestore: db, uid: uid);

      final created = (await repo.watchProfile().first)!;
      expect(created.uid, uid);
      expect(created.fullName, 'Synthetic Student');
      expect(created.university, isNull);
      expect(created.timeZone, 'Africa/Cairo');
      expect(created.onboardingCompleted, isFalse);

      // Name/university/onboarding do not affect planning.
      await repo.updateProfile(
        created.copyWith(
          fullName: '  Mona Adel ',
          university: ' MIU ',
          onboardingCompleted: true,
          // Ignored: the repository never rewrites email or createdAt.
          email: 'changed@example.test',
          createdAt: DateTime.utc(2020),
          updatedAt: DateTime.utc(2030),
        ),
      );
      var stored = await serverProfile(uid);
      expect(stored.fullName, 'Mona Adel');
      expect(stored.university, 'MIU');
      expect(stored.onboardingCompleted, isTrue);
      expect(stored.email, created.email);
      expect(stored.createdAt, created.createdAt);
      expect(stored.updatedAt.isBefore(DateTime.utc(2030)), isTrue);
      expect(await inputRevision(uid), 0);

      // Clearing the university writes an explicit null.
      await repo.updateProfile(stored.copyWith(university: null));
      final raw = (await userDoc(
        uid,
      ).get(const GetOptions(source: Source.server))).data()!;
      expect(raw.containsKey('university'), isTrue);
      expect(raw['university'], isNull);
      expect(await inputRevision(uid), 0);

      // A time-zone change moves planned days: bump inputRevision once.
      stored = await serverProfile(uid);
      await repo.updateProfile(stored.copyWith(timeZone: 'Europe/London'));
      expect((await serverProfile(uid)).timeZone, 'Europe/London');
      expect(await inputRevision(uid), 1);
      await repo.updateProfile(
        (await serverProfile(uid)).copyWith(fullName: 'Mona A. Adel'),
      );
      expect(await inputRevision(uid), 1);
    },
  );

  test('updatedAt is never stored before createdAt', () async {
    final uid = await newStudent();
    final repo = FirebaseStudentRepository(
      firestore: db,
      uid: uid,
      clock: FixedClock(DateTime.utc(2000)),
    );
    final created = (await repo.watchProfile().first)!;
    await repo.updateProfile(created.copyWith(fullName: 'Early Clock'));
    final stored = await serverProfile(uid);
    expect(stored.fullName, 'Early Clock');
    expect(stored.updatedAt, created.createdAt);
  });

  test('another student cannot read or write this profile', () async {
    final victim = await newStudent();
    await auth.logout();
    final intruder = await newStudent();
    expect(intruder, isNot(victim));

    final repo = FirebaseStudentRepository(firestore: db, uid: victim);
    await expectLater(
      userDoc(victim).get(const GetOptions(source: Source.server)),
      throwsA(
        isA<FirebaseException>().having(
          (e) => e.code,
          'code',
          'permission-denied',
        ),
      ),
    );
    final own = FirebaseStudentRepository(firestore: db, uid: intruder);
    final mine = (await own.watchProfile().first)!;
    // The repository refuses a profile of another UID before writing.
    expect(
      () => own.updateProfile(
        StudentProfile(
          uid: victim,
          fullName: 'Hijack',
          email: mine.email,
          timeZone: 'UTC',
          onboardingCompleted: true,
          createdAt: mine.createdAt,
          updatedAt: mine.updatedAt,
        ),
      ),
      throwsArgumentError,
    );
    // And the rules refuse the write itself.
    await expectLater(
      repo.updateProfile(mine.copyWith(uid: victim)),
      throwsA(isA<FirebaseException>()),
    );
  });
}
