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
        notifications: const NotificationPreferences.allEnabled().withType(
          NotificationType.exam,
          enabled: false,
        ),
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
        'deadline': {'enabled': true},
        'exam': {'enabled': false},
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
    });
  });
}
