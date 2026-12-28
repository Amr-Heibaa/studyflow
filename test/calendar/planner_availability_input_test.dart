// SF-015 (SFP-19): the planner receives exactly the availability and
// preferences the student saved. Fakes only; no Firebase.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/planner/domain/planner_input.dart';
import 'package:studyflow/features/planner/presentation/planner_availability_input.dart';
import 'package:studyflow/features/settings/data/firebase_settings_repository.dart';
import 'package:studyflow/features/settings/providers/settings_providers.dart';
import 'package:studyflow/models/availability_override.dart';
import 'package:studyflow/models/calendar_enums.dart';
import 'package:studyflow/models/local_date.dart';
import 'package:studyflow/models/minute_range.dart';
import 'package:studyflow/models/study_availability.dart';
import 'package:studyflow/models/user_settings.dart';

import '../models/calendar_fake_repositories.dart';

final _now = DateTime.utc(2026, 12, 10, 6);
final _today = LocalDate(2026, 12, 10);

StudyAvailability _weekly() => StudyAvailability(
  days: {
    1: [MinuteRange(540, 660), MinuteRange(1080, 1200)],
    3: [MinuteRange(600, 720)],
    6: [MinuteRange(0, 1440)], // a whole free day
  },
  updatedAt: _now,
);

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  group('mapping', () {
    test('weekly availability keeps every weekday and slot', () {
      final stored = _weekly();
      final weekly = toWeeklyAvailability(stored);

      for (var day = 1; day <= 7; day++) {
        expect(weekly.days[day], stored.slotsFor(day), reason: 'day $day');
      }
    });

    test('overrides keep null (weekly applies), [] (unavailable) and busy', () {
      final keep = AvailabilityOverride(
        localDate: _today,
        blockedSlots: [MinuteRange(840, 900)],
        updatedAt: _now,
      );
      final off = AvailabilityOverride(
        localDate: _today.addDays(1),
        availableSlots: const [],
        updatedAt: _now,
      );
      final replace = AvailabilityOverride(
        localDate: _today.addDays(2),
        availableSlots: [MinuteRange(780, 840)],
        updatedAt: _now,
      );

      final mapped = toDateOverrides([keep, off, replace]);

      expect(mapped[_today]!.availableSlots, isNull);
      expect(mapped[_today]!.blockedSlots, [MinuteRange(840, 900)]);
      expect(mapped[_today.addDays(1)]!.availableSlots, isEmpty);
      expect(mapped[_today.addDays(1)]!.availableSlots, isNotNull);
      expect(mapped[_today.addDays(2)]!.availableSlots, [
        MinuteRange(780, 840),
      ]);
    });
  });

  group('plannerAvailabilityInputProvider', () {
    late FakeAvailabilityRepository availability;
    late FakeSettingsRepository settings;
    late ProviderContainer container;

    setUp(() {
      availability = FakeAvailabilityRepository(
        now: () => _now,
        weekly: _weekly(),
        overrides: [
          AvailabilityOverride(
            localDate: _today.addDays(-1), // yesterday: outside horizon
            availableSlots: const [],
            updatedAt: _now,
          ),
          AvailabilityOverride(
            localDate: _today,
            blockedSlots: [MinuteRange(600, 630)],
            updatedAt: _now,
          ),
          AvailabilityOverride(
            localDate: _today.addDays(PlanInput.horizonDays - 1), // last day
            availableSlots: const [],
            updatedAt: _now,
          ),
          AvailabilityOverride(
            localDate: _today.addDays(PlanInput.horizonDays), // day 8: out
            availableSlots: const [],
            updatedAt: _now,
          ),
        ],
      );
      settings = FakeSettingsRepository(
        now: () => _now,
        seed: UserSettings.defaults(
          updatedAt: _now,
        ).copyWith(sessionMinutes: 45, breakMinutes: 5, dailyLimitMinutes: 180),
      );
      container = ProviderContainer(
        overrides: [
          availabilityRepositoryProvider.overrideWithValue(availability),
          settingsRepositoryProvider.overrideWithValue(settings),
          calendarClockProvider.overrideWithValue(FixedClock(_now)),
        ],
      );
      addTearDown(container.dispose);
      // Riverpod 3 pauses providers nobody listens to; the planner screen
      // listens in the app, so the tests do too.
      container.listen(plannerAvailabilityInputProvider, (_, _) {});
    });

    Future<PlannerAvailabilityInput> load() async {
      await pumpEventQueue();
      return container.read(plannerAvailabilityInputProvider).requireValue;
    }

    test('passes the saved data through unchanged', () async {
      final input = await load();

      final stored = _weekly();
      for (var day = 1; day <= 7; day++) {
        expect(input.weekly.days[day], stored.slotsFor(day));
      }
      expect(input.prefs.sessionMinutes, 45);
      expect(input.prefs.breakMinutes, 5);
      expect(input.prefs.dailyLimitMinutes, 180);
    });

    test('includes only overrides inside the seven-day horizon', () async {
      final input = await load();

      expect(input.overrides.keys, {
        _today,
        _today.addDays(PlanInput.horizonDays - 1),
      });
      expect(input.overrides[_today]!.availableSlots, isNull);
      expect(input.overrides[_today]!.blockedSlots, [MinuteRange(600, 630)]);
      expect(
        input
            .overrides[_today.addDays(PlanInput.horizonDays - 1)]!
            .availableSlots,
        isEmpty,
      );
    });

    test('updates when the student saves new availability', () async {
      await load();

      await availability.updateWeekly(
        StudyAvailability(
          days: {
            2: [MinuteRange(480, 540)],
          },
          updatedAt: _now,
        ),
      );
      await settings.updateSettings(
        settings.value.copyWith(dailyLimitMinutes: 120),
      );
      await Future<void>.delayed(Duration.zero);

      final input = await load();
      expect(input.weekly.days[1], isEmpty);
      expect(input.weekly.days[2], [MinuteRange(480, 540)]);
      expect(input.prefs.dailyLimitMinutes, 120);
    });
  });

  group('day budget and preference bounds', () {
    test('a day can hold at most its 1440 minutes; overlaps merge', () {
      final stored = StudyAvailability(
        days: {
          6: [
            MinuteRange(0, 900),
            MinuteRange(600, 1440), // overlaps the first
          ],
        },
        updatedAt: _now,
      );
      expect(stored.slotsFor(6), [MinuteRange(0, 1440)]);
      expect(
        toWeeklyAvailability(stored).days[6]!.single.durationMinutes,
        1440,
      );
    });

    test('settings outside D-030 bounds are rejected', () {
      final base = UserSettings.defaults(updatedAt: _now);
      expect(() => base.copyWith(sessionMinutes: 0), throwsA(anything));
      expect(() => base.copyWith(breakMinutes: -1), throwsA(anything));
      expect(() => base.copyWith(dailyLimitMinutes: 1441), throwsA(anything));
      expect(base.copyWith(dailyLimitMinutes: 1440).dailyLimitMinutes, 1440);
      expect(base.copyWith(breakMinutes: 0).breakMinutes, 0);
    });

    test('only session, break and daily limit affect planning', () {
      final base = UserSettings.defaults(updatedAt: _now);
      bool affects(UserSettings after) =>
          FirebaseSettingsRepository.affectsPlanning(base, after);

      expect(affects(base.copyWith(sessionMinutes: 30)), isTrue);
      expect(affects(base.copyWith(breakMinutes: 15)), isTrue);
      expect(affects(base.copyWith(dailyLimitMinutes: 60)), isTrue);
      expect(affects(base.copyWith(theme: ThemePreference.dark)), isFalse);
      expect(
        affects(base.copyWith(updatedAt: _now.add(const Duration(hours: 1)))),
        isFalse,
      );
    });
  });
}
