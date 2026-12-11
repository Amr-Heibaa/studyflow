// SF-015 (SFP-19): FirebaseAvailabilityRepository and
// FirebaseSettingsRepository against the local Firebase Emulator Suite.
// Synthetic accounts only; never runs against the cloud.

// Run (emulators started with `firebase emulators:start --only
// auth,firestore`, Android Emulator connected):
//   flutter test integration_test/availability_emulator_test.dart

library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/calendar/data/firebase_availability_repository.dart';
import 'package:studyflow/features/settings/data/firebase_settings_repository.dart';
import 'package:studyflow/models/availability_override.dart';
import 'package:studyflow/models/calendar_enums.dart';
import 'package:studyflow/models/local_date.dart';
import 'package:studyflow/models/minute_range.dart';
import 'package:studyflow/models/study_availability.dart';
import 'package:studyflow/models/user_settings.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseAuthRepository auth;
  late FirebaseFirestore db;
  final run = DateTime.now().microsecondsSinceEpoch;
  var n = 0;
  final stamp = DateTime.utc(2026, 12, 10, 8, 30);

  setUpAll(() async {
    final env = await FirebaseBootstrap.initialize();
    expect(env.usesEmulator, isTrue, reason: 'must never hit the cloud');
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
  });

  tearDown(() => auth.logout());

  /// Registers a synthetic student (account setup creates plannerState).
  Future<String> newStudent() async {
    final user = await auth.register(
      fullName: 'Synthetic Student',
      email: 'sf015-$run-${n++}@example.test',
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

  FirebaseAvailabilityRepository availabilityFor(String uid) =>
      FirebaseAvailabilityRepository(
        firestore: db,
        uid: uid,
        clock: FixedClock(stamp),
      );

  test('weekly availability round-trips and bumps inputRevision', () async {
    final uid = await newStudent();
    final repo = availabilityFor(uid);

    final initial = await repo.watchAvailability().first;
    expect([for (var d = 1; d <= 7; d++) ...initial.slotsFor(d)], isEmpty);
    expect(await inputRevision(uid), 0);

    final weekly = StudyAvailability(
      days: {
        1: [MinuteRange(1080, 1200), MinuteRange(540, 660)],
        3: [MinuteRange(600, 720), MinuteRange(700, 780)], // overlap: merged
        6: [MinuteRange(0, 1440)],
      },
      updatedAt: DateTime.utc(2000),
    );
    await repo.updateWeekly(weekly);

    final raw = (await userDoc(
      uid,
    ).collection('availability').doc('weekly').get()).data()!;
    expect((raw['days'] as Map).keys.toSet(), {
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      '7',
    });
    expect(raw['days']['2'], isEmpty);
    expect(raw['updatedAt'], isA<Timestamp>());

    final read = await repo.watchAvailability().first;
    expect(read.slotsFor(1), [MinuteRange(540, 660), MinuteRange(1080, 1200)]);
    expect(read.slotsFor(3), [MinuteRange(600, 780)]);
    expect(read.slotsFor(6), [MinuteRange(0, 1440)]);
    expect(read.updatedAt, stamp, reason: 'repository stamps updatedAt');
    expect(await inputRevision(uid), 1);
  });

  test('overrides: [] means unavailable, null keeps weekly, full replace, '
      'range query, delete', () async {
    final uid = await newStudent();
    final repo = availabilityFor(uid);
    final day = LocalDate(2026, 12, 14);

    await repo.saveOverride(
      AvailabilityOverride(
        localDate: day,
        availableSlots: const [],
        updatedAt: stamp,
      ),
    );
    await repo.saveOverride(
      AvailabilityOverride(
        localDate: day.addDays(1),
        blockedSlots: [MinuteRange(840, 900)],
        updatedAt: stamp,
      ),
    );
    await repo.saveOverride(
      AvailabilityOverride(
        localDate: day.addDays(10),
        availableSlots: [MinuteRange(600, 660)],
        updatedAt: stamp,
      ),
    );
    expect(await inputRevision(uid), 3);

    final overrides = userDoc(uid).collection('availabilityOverrides');
    final off = (await overrides.doc('2026-12-14').get()).data()!;
    expect(off['availableSlots'], isA<List<Object?>>());
    expect(off['availableSlots'], isEmpty);
    final keep = (await overrides.doc('2026-12-15').get()).data()!;
    expect(keep.containsKey('availableSlots'), isTrue);
    expect(keep['availableSlots'], isNull, reason: 'explicit null (D-028)');

    final week = await repo
        .watchOverrides(from: day, until: day.addDays(7))
        .first;
    expect([for (final o in week) o.localDate], [day, day.addDays(1)]);
    expect(week[0].availableSlots, isEmpty);
    expect(week[0].availableSlots, isNotNull);
    expect(week[1].availableSlots, isNull);
    expect(week[1].blockedSlots, [MinuteRange(840, 900)]);

    // Saving again replaces the whole document: the old busy time is gone.
    await repo.saveOverride(
      AvailabilityOverride(
        localDate: day.addDays(1),
        availableSlots: [MinuteRange(480, 540)],
        updatedAt: stamp,
      ),
    );
    final replaced = (await overrides.doc('2026-12-15').get()).data()!;
    expect(replaced['blockedSlots'], isEmpty);
    expect(await inputRevision(uid), 4);

    await repo.deleteOverride(day);
    expect((await overrides.doc('2026-12-14').get()).exists, isFalse);
    expect(await inputRevision(uid), 5);

    await repo.deleteOverride(LocalDate(2027, 1, 1)); // none: no-op
    expect(await inputRevision(uid), 5);
  });

  test('settings: defaults, planning changes bump inputRevision, theme does '
      'not', () async {
    final uid = await newStudent();
    final repo = FirebaseSettingsRepository(
      firestore: db,
      uid: uid,
      clock: FixedClock(stamp),
    );

    final initial = await repo.watchSettings().first;
    expect(initial.sessionMinutes, UserSettings.defaultSessionMinutes);
    expect(initial.breakMinutes, UserSettings.defaultBreakMinutes);
    expect(initial.dailyLimitMinutes, UserSettings.defaultDailyLimitMinutes);

    await repo.updateSettings(initial.copyWith(theme: ThemePreference.dark));
    expect(await inputRevision(uid), 0, reason: 'theme is not planning input');

    await repo.updateSettings(
      initial.copyWith(
        theme: ThemePreference.dark,
        sessionMinutes: 1,
        breakMinutes: 0,
        dailyLimitMinutes: 1440,
      ),
    );
    expect(await inputRevision(uid), 1);

    // A transaction reaches the local cache only when the server confirms
    // it, so wait for the listener to deliver the saved value.
    final read = await repo
        .watchSettings()
        .firstWhere((s) => s.sessionMinutes == 1)
        .timeout(const Duration(seconds: 10));
    expect(read.theme, ThemePreference.dark);
    expect(read.sessionMinutes, 1);
    expect(read.breakMinutes, 0);
    expect(read.dailyLimitMinutes, 1440);
    expect(read.updatedAt, stamp);
  });

  test('another student cannot read or write this availability', () async {
    final a = await newStudent();
    await availabilityFor(a).updateWeekly(
      StudyAvailability(
        days: {
          1: [MinuteRange(540, 600)],
        },
        updatedAt: stamp,
      ),
    );
    await auth.logout();
    await newStudent(); // signed in as B now

    final intruder = availabilityFor(a);
    // Read from the server: this device's cache still holds A's data from
    // before the switch, but the rules must refuse B (the app never queries
    // another UID; providers are rebuilt per account).
    await expectLater(
      userDoc(a)
          .collection('availability')
          .doc('weekly')
          .get(const GetOptions(source: Source.server)),
      throwsA(
        isA<FirebaseException>().having(
          (e) => e.code,
          'code',
          'permission-denied',
        ),
      ),
    );
    await expectLater(
      intruder.saveOverride(
        AvailabilityOverride(
          localDate: LocalDate(2026, 12, 20),
          availableSlots: const [],
          updatedAt: stamp,
        ),
      ),
      throwsA(isA<FirebaseException>()),
    );
  });
}
