import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

import 'calendar_fixtures.dart';
import 'model_fixtures.dart';

void main() {
  group('TimetableClass', () {
    test('round-trips every schema field without the document ID', () {
      final timetableClass = buildTimetableClass();

      final map = timetableClass.toMap();
      final decoded = TimetableClass.fromMap(id: timetableClass.id, map: map);

      expect(map.keys, {
        'courseId',
        'type',
        'dayOfWeek',
        'startMinute',
        'endMinute',
        'location',
        'createdAt',
        'updatedAt',
      });
      expect(map['type'], 'lecture');
      expect(map['dayOfWeek'], 1);
      expect(map['startMinute'], 540);
      expect(map['endMinute'], 630);
      expect(decoded, timetableClass);
      expect(decoded.durationMinutes, 90);
    });

    test('stores every class type by its schema name', () {
      expect(TimetableClassType.values.map((type) => type.name), [
        'lecture',
        'tutorial',
        'lab',
      ]);
    });

    test('writes an absent location as explicit null', () {
      final timetableClass = buildTimetableClass(location: null);

      expect(timetableClass.toMap(), containsPair('location', null));
      expect(
        TimetableClass.fromMap(id: 'class-1', map: timetableClass.toMap()),
        timetableClass,
      );
    });

    test('accepts ISO weekdays 1 to 7 and a range ending at midnight', () {
      for (var day = DateTime.monday; day <= DateTime.sunday; day++) {
        expect(buildTimetableClass(dayOfWeek: day).dayOfWeek, day);
      }
      final lastSlot = buildTimetableClass(startMinute: 1380, endMinute: 1440);
      expect(lastSlot.endMinute, minutesPerDay);
    });

    test('rejects weekdays outside 1 to 7', () {
      for (final day in [0, 8, -1]) {
        expect(
          () => buildTimetableClass(dayOfWeek: day),
          throwsA(
            isA<ModelValidationException>().having(
              (error) => error.errors,
              'errors',
              contains(
                'dayOfWeek must be an ISO weekday from 1 (Monday) to 7 (Sunday)',
              ),
            ),
          ),
        );
      }
    });

    test('rejects empty, reversed and out-of-day ranges', () {
      for (final (start, end) in [
        (600, 600),
        (630, 540),
        (-10, 60),
        (1380, 1441),
        (1440, 1500),
      ]) {
        expect(
          () => buildTimetableClass(startMinute: start, endMinute: end),
          throwsA(isA<ModelValidationException>()),
          reason: '[$start, $end) must be rejected',
        );
      }
    });

    test('rejects blank identifiers and location', () {
      expect(
        () => TimetableClass(
          id: ' ',
          courseId: '',
          type: TimetableClassType.lab,
          dayOfWeek: 2,
          startMinute: 600,
          endMinute: 720,
          location: '',
          createdAt: updatedAt,
          updatedAt: createdAt,
        ),
        throwsA(
          isA<ModelValidationException>().having(
            (error) => error.errors,
            'errors',
            containsAll([
              'id is required',
              'courseId is required',
              'location must be null or non-empty',
              'updatedAt cannot be before createdAt',
            ]),
          ),
        ),
      );
    });

    test('normalizes timestamps to UTC', () {
      final timetableClass = buildTimetableClass().copyWith(
        createdAt: DateTime(2026, 12, 1, 10),
        updatedAt: DateTime(2026, 12, 1, 11),
      );

      expect(timetableClass.createdAt.isUtc, isTrue);
      expect(timetableClass.updatedAt.isUtc, isTrue);
    });

    test('rejects wrongly typed or unknown stored values', () {
      final map = buildTimetableClass().toMap();

      expect(
        () => TimetableClass.fromMap(
          id: 'class-1',
          map: {...map, 'dayOfWeek': '1'},
        ),
        throwsFormatException,
      );
      expect(
        () => TimetableClass.fromMap(
          id: 'class-1',
          map: {...map, 'type': 'seminar'},
        ),
        throwsFormatException,
      );
      expect(
        () => TimetableClass.fromMap(
          id: 'class-1',
          map: {...map}..remove('startMinute'),
        ),
        throwsFormatException,
      );
    });

    test('copyWith can clear the location', () {
      final cleared = buildTimetableClass().copyWith(location: null);

      expect(cleared.location, isNull);
    });
  });
}
