// SF-010 (SFP-14): setup gate provider, planning readiness and the pure
// setup/profile rules.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/courses/domain/course_colors.dart';
import 'package:studyflow/features/onboarding/domain/setup_defaults.dart';
import 'package:studyflow/features/onboarding/providers/onboarding_providers.dart';
import 'package:studyflow/features/profile/domain/profile_validators.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/calendar_fake_repositories.dart';
import '../models/fake_repositories.dart';

final _at = DateTime.utc(2026, 12, 10);

StudentProfile _profile({String uid = 'u1', bool completed = false}) =>
    StudentProfile(
      uid: uid,
      fullName: 'Test Student',
      email: '$uid@example.test',
      timeZone: 'Africa/Cairo',
      onboardingCompleted: completed,
      createdAt: _at,
      updatedAt: _at,
    );

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  group('firstTimeSetupProvider', () {
    Future<FirstTimeSetup> resolve(
      Stream<StudentProfile?> Function() profile, {
      String? uid = 'u1',
    }) async {
      final container = ProviderContainer(
        overrides: [
          currentUidProvider.overrideWithValue(uid),
          studentRepositoryProvider.overrideWithValue(FakeStudentRepository()),
          studentProfileOf.overrideWith((ref, _) => profile()),
        ],
      );
      addTearDown(container.dispose);
      container.listen(firstTimeSetupProvider, (_, _) {});
      await pumpEventQueue();
      return container.read(firstTimeSetupProvider);
    }

    test('checking while signed out or loading', () async {
      expect(
        await resolve(() => Stream.value(_profile()), uid: null),
        FirstTimeSetup.checking,
      );
      final never = StreamController<StudentProfile?>();
      addTearDown(never.close);
      expect(await resolve(() => never.stream), FirstTimeSetup.checking);
    });

    test(
      'required only for the signed-in student with setup pending',
      () async {
        expect(
          await resolve(() => Stream.value(_profile())),
          FirstTimeSetup.required,
        );
        expect(
          await resolve(() => Stream.value(_profile(completed: true))),
          FirstTimeSetup.done,
        );
        expect(
          await resolve(() => Stream.value(_profile(uid: 'other'))),
          FirstTimeSetup.done,
        );
      },
    );

    test(
      'never traps the student when the profile is missing or fails',
      () async {
        expect(await resolve(() => Stream.value(null)), FirstTimeSetup.done);
        expect(
          await resolve(() => Stream.error(StateError('denied'))),
          FirstTimeSetup.done,
        );
      },
    );
  });

  group('planningSetupProvider', () {
    final today = LocalDate(2026, 12, 10);

    Future<PlanningSetupStatus> resolve(FakeAvailabilityRepository repo) async {
      final container = ProviderContainer(
        overrides: [
          availabilityRepositoryProvider.overrideWithValue(repo),
          calendarClockProvider.overrideWithValue(
            FixedClock(DateTime(2026, 12, 10, 10)),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(planningSetupProvider, (_, _) {});
      await pumpEventQueue();
      return container.read(planningSetupProvider).requireValue;
    }

    test('blocks generation until there is study time', () async {
      final empty = await resolve(FakeAvailabilityRepository(now: () => _at));
      expect(empty.canGeneratePlan, isFalse);
      expect(empty.missing, ['Add your study availability']);

      final weekly = await resolve(
        FakeAvailabilityRepository(
          now: () => _at,
          weekly: StudyAvailability(
            days: {
              3: [MinuteRange(600, 660)],
            },
            updatedAt: _at,
          ),
        ),
      );
      expect(weekly.canGeneratePlan, isTrue);
      expect(weekly.missing, isEmpty);
    });

    test('a dated change adds time only when it has slots', () async {
      AvailabilityOverride change(List<MinuteRange>? slots) =>
          AvailabilityOverride(
            localDate: today.addDays(1),
            availableSlots: slots,
            updatedAt: _at,
          );
      final withTime = await resolve(
        FakeAvailabilityRepository(
          now: () => _at,
          overrides: [
            change([MinuteRange(600, 700)]),
          ],
        ),
      );
      expect(withTime.canGeneratePlan, isTrue);

      final dayOff = await resolve(
        FakeAvailabilityRepository(now: () => _at, overrides: [change([])]),
      );
      expect(dayOff.canGeneratePlan, isFalse);
    });
  });

  group('setup rules', () {
    test('course codes are normalized and checked', () {
      expect(SetupCourseRules.normalizeCode(' csc 422 '), 'CSC422');
      expect(SetupCourseRules.code('', const []), 'Enter the code.');
      expect(SetupCourseRules.code('CS42', const []), isNotNull);
      expect(SetupCourseRules.code('COMPS422', const []), isNotNull);
      expect(SetupCourseRules.code('mth101', const []), isNull);
      expect(SetupCourseRules.code('mth 101', ['MTH101']), 'Already added.');
      expect(SetupCourseRules.name(' '), 'Enter the course name.');
      expect(SetupCourseRules.name('x' * 101), isNotNull);
      expect(SetupCourseRules.name('Algorithms'), isNull);
    });

    test('a switched-on day gets the prototype default time', () {
      for (var day = DateTime.monday; day <= DateTime.friday; day++) {
        expect(SetupDefaults.studySlotFor(day), MinuteRange(1080, 1260));
      }
      expect(
        SetupDefaults.studySlotFor(DateTime.saturday),
        MinuteRange(600, 780),
      );
      expect(
        SetupDefaults.studySlotFor(DateTime.sunday),
        MinuteRange(600, 780),
      );
    });

    test('a stored value outside the chips is still offered', () {
      expect(SetupDefaults.choicesWith([25, 50], 50), [25, 50]);
      expect(SetupDefaults.choicesWith([25, 50], 40), [25, 40, 50]);
    });

    test('chip values are inside the approved settings bounds (D-030)', () {
      for (final session in SetupDefaults.sessionChoices) {
        for (final pause in SetupDefaults.breakChoices) {
          for (final limit in SetupDefaults.dailyLimitChoices) {
            expect(
              UserSettings.validateFields(
                sessionMinutes: session,
                breakMinutes: pause,
                dailyLimitMinutes: limit,
              ),
              isEmpty,
            );
          }
        }
      }
    });

    test('setup colours take the SF-011 course swatches in turn', () {
      final swatches = [for (final o in courseColorOptions) o.hex];
      expect(
        [for (var i = 0; i < swatches.length; i++) setupCourseColor(i)],
        [...swatches],
      );
      expect(setupCourseColor(swatches.length), swatches.first);
      for (final hex in swatches) {
        expect(courseColorPattern.hasMatch(hex), isTrue);
      }
    });
  });

  group('profile rules', () {
    test('time zone needs an IANA shape', () {
      for (final zone in ['Africa/Cairo', 'UTC', 'America/Argentina/Salta']) {
        expect(ProfileValidators.timeZone(zone), isNull, reason: zone);
      }
      for (final zone in ['', 'Cairo', 'Africa/', 'GMT+2', 'Africa Cairo']) {
        expect(ProfileValidators.timeZone(zone), isNotNull, reason: zone);
      }
    });

    test('time zone must be one the app can convert dates in', () {
      for (final zone in [
        'Africa/Cairoo',
        'africa/cairo',
        'Asia/Calcutta', // An outdated name of Asia/Kolkata.
      ]) {
        expect(
          ProfileValidators.timeZone(zone),
          'Unknown time zone. Use one like Africa/Cairo.',
          reason: zone,
        );
      }
      for (final zone in ['Asia/Kolkata', 'Asia/Riyadh', ' Africa/Cairo ']) {
        expect(ProfileValidators.timeZone(zone), isNull, reason: zone);
      }
    });

    test('university is optional but bounded', () {
      expect(ProfileValidators.university(null), isNull);
      expect(ProfileValidators.university('  '), isNull);
      expect(ProfileValidators.university('x' * 121), isNotNull);
    });

    test('initials come from the first and last name', () {
      expect(ProfileValidators.initials('Mona Adel'), 'MA');
      expect(ProfileValidators.initials('  mona  '), 'M');
      expect(ProfileValidators.initials('Mona A. el Adel'), 'MA');
      expect(ProfileValidators.initials(' '), '?');
    });
  });
}
