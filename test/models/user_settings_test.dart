import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

import 'calendar_fixtures.dart';
import 'model_fixtures.dart';

void main() {
  group('UserSettings', () {
    test('defaults match DATABASE_DESIGN.md', () {
      final settings = buildUserSettings();

      expect(settings.theme, ThemePreference.system);
      expect(settings.sessionMinutes, 50);
      expect(settings.breakMinutes, 10);
      expect(settings.dailyLimitMinutes, 240);
      for (final type in NotificationType.values) {
        expect(settings.notifications.isEnabled(type), isTrue);
      }
    });

    test('round-trips every schema field', () {
      final settings = buildUserSettings().copyWith(
        theme: ThemePreference.dark,
        sessionMinutes: 45,
        breakMinutes: 0,
        dailyLimitMinutes: 300,
        notifications: const NotificationPreferences.allEnabled()
            .withLeadMinutes(2880)
            .withType(NotificationType.exam, enabled: false),
      );

      final map = settings.toMap();
      final decoded = UserSettings.fromMap(map: map);

      expect(map.keys, {
        'theme',
        'sessionMinutes',
        'breakMinutes',
        'dailyLimitMinutes',
        'notifications',
        'updatedAt',
      });
      expect(map['theme'], 'dark');
      expect(map['notifications'], {
        'deadline': {'enabled': true, 'leadMinutes': 2880},
        'exam': {'enabled': false, 'leadMinutes': 2880},
        'classReminder': {'enabled': true},
        'studySession': {'enabled': true},
        'missedSession': {'enabled': true},
      });
      expect(decoded, settings);
      expect(decoded.notifications.isEnabled(NotificationType.exam), isFalse);
    });

    test('stores theme values by their schema names', () {
      expect(ThemePreference.values.map((theme) => theme.name), [
        'light',
        'dark',
        'system',
      ]);
    });

    test('rejects non-positive session/limit and negative break', () {
      expect(
        () => UserSettings(
          theme: ThemePreference.light,
          sessionMinutes: 0,
          breakMinutes: -1,
          dailyLimitMinutes: 0,
          notifications: const NotificationPreferences.allEnabled(),
          updatedAt: updatedAt,
        ),
        throwsA(
          isA<ModelValidationException>().having(
            (error) => error.errors,
            'errors',
            [
              'sessionMinutes must be from 1 to 1440',
              'breakMinutes must be from 0 to 1440',
              'dailyLimitMinutes must be from 1 to 1440',
            ],
          ),
        ),
      );
    });

    test('rejects values longer than one day', () {
      for (final settings in [
        () => buildUserSettings().copyWith(sessionMinutes: 1441),
        () => buildUserSettings().copyWith(breakMinutes: 1441),
        () => buildUserSettings().copyWith(dailyLimitMinutes: 1441),
      ]) {
        expect(settings, throwsA(isA<ModelValidationException>()));
      }
    });

    test('accepts the inclusive D-030 boundaries', () {
      final minimum = buildUserSettings().copyWith(
        sessionMinutes: 1,
        breakMinutes: 0,
        dailyLimitMinutes: 1,
      );
      final maximum = buildUserSettings().copyWith(
        sessionMinutes: 1440,
        breakMinutes: 1440,
        dailyLimitMinutes: 1440,
      );

      expect(minimum.sessionMinutes, 1);
      expect(minimum.breakMinutes, 0);
      expect(minimum.dailyLimitMinutes, 1);
      expect(maximum.sessionMinutes, 1440);
      expect(maximum.breakMinutes, 1440);
      expect(maximum.dailyLimitMinutes, 1440);
    });

    test('allows a session longer than the daily limit (no extra rules)', () {
      final settings = buildUserSettings().copyWith(
        sessionMinutes: 120,
        dailyLimitMinutes: 60,
      );

      expect(settings.sessionMinutes, greaterThan(settings.dailyLimitMinutes));
    });

    test('normalizes updatedAt to UTC', () {
      final settings = UserSettings.defaults(
        updatedAt: DateTime(2026, 12, 1, 10),
      );

      expect(settings.updatedAt.isUtc, isTrue);
    });

    test('rejects wrongly typed or unknown stored values', () {
      final map = buildUserSettings().toMap();

      expect(
        () => UserSettings.fromMap(map: {...map, 'theme': 'blue'}),
        throwsFormatException,
      );
      expect(
        () => UserSettings.fromMap(map: {...map, 'sessionMinutes': 50.5}),
        throwsFormatException,
      );
      expect(
        () => UserSettings.fromMap(map: {...map, 'notifications': true}),
        throwsFormatException,
      );
    });
  });

  group('NotificationPreferences', () {
    test('a type missing from storage reads as enabled', () {
      final preferences = NotificationPreferences.fromMap({
        'deadline': {'enabled': false},
      });

      expect(preferences.isEnabled(NotificationType.deadline), isFalse);
      expect(preferences.isEnabled(NotificationType.studySession), isTrue);
    });

    test('rejects unknown types and malformed entries', () {
      expect(
        () => NotificationPreferences.fromMap({
          'quizAlarm': {'enabled': true},
        }),
        throwsFormatException,
      );
      expect(
        () => NotificationPreferences.fromMap({'deadline': true}),
        throwsFormatException,
      );
      expect(
        () => NotificationPreferences.fromMap({
          'deadline': {'enabled': 'yes'},
        }),
        throwsFormatException,
      );
    });

    test('settings saved before lead times read as 1 day', () {
      final preferences = NotificationPreferences.fromMap({
        for (final type in NotificationType.values)
          type.name: {'enabled': type != NotificationType.exam},
      });

      expect(preferences.leadMinutes(NotificationType.deadline), 1440);
      expect(preferences.leadMinutes(NotificationType.exam), 1440);
      expect(preferences.isEnabled(NotificationType.exam), isFalse);
      expect(preferences.isEnabled(NotificationType.deadline), isTrue);
    });

    test('every supported lead time round-trips and keeps the switches', () {
      expect(NotificationPreferences.leadMinutesChoices, [
        60,
        1440,
        2880,
        10080,
      ]);
      final off = const NotificationPreferences.allEnabled().withType(
        NotificationType.classReminder,
        enabled: false,
      );
      for (final minutes in NotificationPreferences.leadMinutesChoices) {
        final changed = off.withLeadMinutes(minutes);
        final decoded = NotificationPreferences.fromMap(changed.toMap());
        expect(decoded, changed);
        expect(decoded.leadMinutes(NotificationType.deadline), minutes);
        expect(decoded.leadMinutes(NotificationType.exam), minutes);
        expect(decoded.isEnabled(NotificationType.classReminder), isFalse);
        final on = decoded.withType(
          NotificationType.classReminder,
          enabled: true,
        );
        expect(on.leadMinutes(NotificationType.exam), minutes);
      }
    });

    test('rejects unsupported lead times', () {
      for (final minutes in [0, 15, 1440.5, '1440', null]) {
        expect(
          () => NotificationPreferences.fromMap({
            'exam': {'enabled': true, 'leadMinutes': minutes},
          }),
          throwsFormatException,
        );
      }
      expect(
        () => const NotificationPreferences.allEnabled().withLeadMinutes(30),
        throwsArgumentError,
      );
      expect(
        () => NotificationPreferences(
          const {},
          leadMinutes: const {NotificationType.classReminder: 60},
        ),
        throwsArgumentError,
      );
    });

    test('equality compares every switch', () {
      const all = NotificationPreferences.allEnabled();
      final explicit = NotificationPreferences({
        for (final type in NotificationType.values) type: true,
      });

      expect(explicit, all);
      expect(explicit.hashCode, all.hashCode);
      expect(
        all.withType(NotificationType.deadline, enabled: false),
        isNot(all),
      );
      expect(all.withLeadMinutes(1440), all);
      expect(all.withLeadMinutes(60), isNot(all));
    });
  });
}
