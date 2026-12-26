import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

import 'calendar_fake_repositories.dart';
import 'calendar_fixtures.dart';
import 'model_fixtures.dart';

void main() {
  group('FakeClassRepository', () {
    late FakeClassRepository repository;

    setUp(() {
      repository = FakeClassRepository(
        seed: [
          buildTimetableClass(id: 'wed', dayOfWeek: DateTime.wednesday),
          buildTimetableClass(id: 'mon-late', startMinute: 720, endMinute: 780),
          buildTimetableClass(id: 'mon-early'),
        ],
      );
    });

    tearDown(() => repository.close());

    test('watches classes ordered by weekday then start minute', () async {
      final first = await repository.watchClasses().first;

      expect(first.map((c) => c.id), ['mon-early', 'mon-late', 'wed']);
    });

    test('emits live changes and counts planning-affecting writes', () async {
      final expectation = expectLater(
        repository.watchClasses().map((classes) => classes.length),
        emitsInOrder([3, 4, 4, 3]),
      );

      await repository.add(
        buildTimetableClass(id: 'sun', dayOfWeek: DateTime.sunday),
      );
      await repository.update(
        buildTimetableClass(
          id: 'sun',
          dayOfWeek: DateTime.sunday,
        ).copyWith(location: 'Lab 3'),
      );
      await repository.delete('wed');

      await expectation;
      expect(repository.inputRevision, 3);
    });

    test('rejects duplicate IDs and unknown classes', () async {
      await expectLater(
        repository.add(buildTimetableClass(id: 'wed')),
        throwsStateError,
      );
      await expectLater(repository.delete('missing'), throwsStateError);
      expect(repository.inputRevision, 0);
    });
  });

  group('FakeSettingsRepository', () {
    late FakeSettingsRepository repository;

    setUp(() {
      repository = FakeSettingsRepository(now: () => updatedAt);
    });

    tearDown(() => repository.close());

    test('emits defaults while no settings document exists', () async {
      expect(
        await repository.watchSettings().first,
        UserSettings.defaults(updatedAt: updatedAt),
      );
    });

    test('bumps inputRevision only for planning fields', () async {
      final defaults = buildUserSettings();

      await repository.updateSettings(
        defaults.copyWith(theme: ThemePreference.dark),
      );
      expect(repository.inputRevision, 0);

      await repository.updateSettings(
        repository.value.copyWith(dailyLimitMinutes: 180),
      );
      expect(repository.inputRevision, 1);
      expect(repository.value.theme, ThemePreference.dark);
      expect(repository.value.dailyLimitMinutes, 180);
    });

    test('editSettings changes the latest stored value (D-046)', () async {
      final read = repository.value;
      await repository.updateSettings(read.copyWith(dailyLimitMinutes: 180));
      await repository.editSettings(
        (current) => current.copyWith(theme: ThemePreference.dark),
      );
      expect(repository.value.dailyLimitMinutes, 180);
      expect(repository.value.theme, ThemePreference.dark);
      expect(repository.inputRevision, 1, reason: 'the theme is not planning');
    });
  });

  group('FakeAvailabilityRepository', () {
    late FakeAvailabilityRepository repository;
    final today = LocalDate(2026, 12, 7);

    setUp(() {
      repository = FakeAvailabilityRepository(
        now: () => updatedAt,
        overrides: [
          buildReplacingOverride(),
          AvailabilityOverride(
            localDate: LocalDate(2026, 12, 20),
            availableSlots: const [],
            updatedAt: updatedAt,
          ),
        ],
      );
    });

    tearDown(() => repository.close());

    test('emits an empty weekly schedule for a new account', () async {
      final weekly = await repository.watchAvailability().first;

      expect(weekly, StudyAvailability.empty(updatedAt: updatedAt));
      expect(weekly.slotsFor(DateTime.monday), isEmpty);
    });

    test('gives the planner overrides inside its seven-day horizon', () async {
      final horizon = await repository
          .watchOverrides(from: today, until: today.addDays(7))
          .first;

      expect(horizon.map((override) => override.id), ['2026-12-10']);
    });

    test('streams weekly and override changes and counts each write', () async {
      final weeklyExpectation = expectLater(
        repository.watchAvailability().map(
          (weekly) => weekly.slotsFor(DateTime.monday).length,
        ),
        emitsInOrder([0, 1]),
      );
      final overrideExpectation = expectLater(
        repository
            .watchOverrides(from: today, until: today.addDays(7))
            .map((list) => list.map((override) => override.id).toList()),
        emitsInOrder([
          ['2026-12-10'],
          ['2026-12-08', '2026-12-10'],
          ['2026-12-08'],
        ]),
      );

      await repository.updateWeekly(buildWeeklyAvailability());
      await repository.saveOverride(
        AvailabilityOverride(
          localDate: today.addDays(1),
          blockedSlots: [MinuteRange(600, 660)],
          updatedAt: updatedAt,
        ),
      );
      await repository.deleteOverride(LocalDate(2026, 12, 10));
      await repository.deleteOverride(LocalDate(2026, 12, 31));

      await weeklyExpectation;
      await overrideExpectation;
      expect(repository.inputRevision, 3);
    });

    test('saving the same date replaces the previous override', () async {
      await repository.saveOverride(
        buildReplacingOverride().copyWith(availableSlots: null),
      );

      final horizon = repository.overridesBetween(today, today.addDays(7));
      expect(horizon, hasLength(1));
      expect(horizon.single.replacesWeekly, isFalse);
    });
  });
}
