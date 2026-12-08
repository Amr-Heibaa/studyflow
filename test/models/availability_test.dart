import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

import 'calendar_fixtures.dart';
import 'model_fixtures.dart';

void main() {
  group('StudyAvailability', () {
    test('weekly example round-trips with all seven weekdays stored', () {
      final weekly = buildWeeklyAvailability();

      final map = weekly.toMap();
      final decoded = StudyAvailability.fromMap(map: map);

      expect(map['days'], {
        '1': [
          {'startMinute': 1020, 'endMinute': 1260},
        ],
        '2': <Object?>[],
        '3': [
          {'startMinute': 540, 'endMinute': 720},
          {'startMinute': 960, 'endMinute': 1080},
        ],
        '4': <Object?>[],
        '5': <Object?>[],
        '6': [
          {'startMinute': 600, 'endMinute': 900},
        ],
        '7': <Object?>[],
      });
      expect(decoded, weekly);
      expect(decoded.hashCode, weekly.hashCode);
    });

    test('normalizes overlapping and touching intervals on save', () {
      final weekly = StudyAvailability(
        days: {
          DateTime.tuesday: [
            MinuteRange(600, 660),
            MinuteRange(540, 610),
            MinuteRange(660, 700),
          ],
        },
        updatedAt: updatedAt,
      );

      expect(weekly.slotsFor(DateTime.tuesday), [MinuteRange(540, 700)]);
    });

    test('a missing or empty weekday means not available', () {
      final empty = StudyAvailability.empty(updatedAt: updatedAt);
      final decoded = StudyAvailability.fromMap(
        map: {
          'days': {
            '1': [
              {'startMinute': 60, 'endMinute': 120},
            ],
          },
          'updatedAt': updatedAt,
        },
      );

      expect(empty.slotsFor(DateTime.monday), isEmpty);
      expect(decoded.slotsFor(DateTime.friday), isEmpty);
      expect(decoded.slotsOn(LocalDate(2026, 12, 7)), [MinuteRange(60, 120)]);
    });

    test('rejects weekday keys outside 1 to 7', () {
      expect(
        () => StudyAvailability(days: {0: const []}, updatedAt: updatedAt),
        throwsA(isA<ModelValidationException>()),
      );
      for (final key in ['8', 'mon', '01']) {
        expect(
          () => StudyAvailability.fromMap(
            map: {
              'days': {key: <Object?>[]},
              'updatedAt': updatedAt,
            },
          ),
          anyOf(
            throwsFormatException,
            throwsA(isA<ModelValidationException>()),
          ),
          reason: 'key "$key" must be rejected',
        );
      }
    });
  });

  group('AvailabilityOverride', () {
    test('replacement example round-trips', () {
      final override = buildReplacingOverride();

      final map = override.toMap();
      final decoded = AvailabilityOverride.fromMap(id: override.id, map: map);

      expect(override.id, '2026-12-10');
      expect(map, {
        'localDate': '2026-12-10',
        'availableSlots': [
          {'startMinute': 480, 'endMinute': 600},
        ],
        'blockedSlots': [
          {'startMinute': 540, 'endMinute': 570},
        ],
        'updatedAt': updatedAt,
      });
      expect(decoded, override);
      expect(decoded.replacesWeekly, isTrue);
    });

    test('keeps null (weekly applies) apart from [] (not available)', () {
      final keepWeekly = AvailabilityOverride(
        localDate: LocalDate(2026, 12, 11),
        blockedSlots: [MinuteRange(780, 840)],
        updatedAt: updatedAt,
      );
      final dayOff = keepWeekly.copyWith(availableSlots: <MinuteRange>[]);

      expect(keepWeekly.toMap(), containsPair('availableSlots', null));
      expect(dayOff.toMap(), containsPair('availableSlots', <Object?>[]));
      expect(
        AvailabilityOverride.fromMap(
          id: '2026-12-11',
          map: keepWeekly.toMap(),
        ).replacesWeekly,
        isFalse,
      );
      final decodedDayOff = AvailabilityOverride.fromMap(
        id: '2026-12-11',
        map: dayOff.toMap(),
      );
      expect(decodedDayOff.replacesWeekly, isTrue);
      expect(decodedDayOff.availableSlots, isEmpty);
      expect(decodedDayOff, isNot(keepWeekly));
    });

    test('an absent availableSlots field reads as weekly applies', () {
      final decoded = AvailabilityOverride.fromMap(
        id: '2026-12-12',
        map: {'localDate': '2026-12-12', 'updatedAt': updatedAt},
      );

      expect(decoded.replacesWeekly, isFalse);
      expect(decoded.blockedSlots, isEmpty);
    });

    test('rejects a document ID that differs from localDate', () {
      expect(
        () => AvailabilityOverride.fromMap(
          id: '2026-12-09',
          map: buildReplacingOverride().toMap(),
        ),
        throwsA(isA<ModelValidationException>()),
      );
      expect(
        () => AvailabilityOverride.fromMap(
          id: '2026-12-10',
          map: {...buildReplacingOverride().toMap(), 'localDate': '10/12/2026'},
        ),
        throwsFormatException,
      );
    });
  });
}
