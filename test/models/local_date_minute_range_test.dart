import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

void main() {
  group('LocalDate', () {
    test('parses and prints the stored YYYY-MM-DD form', () {
      final date = LocalDate.parse('2026-12-07');

      expect(date, LocalDate(2026, 12, 7));
      expect(date.toIsoString(), '2026-12-07');
      expect(LocalDate(987, 1, 2).toIsoString(), '0987-01-02');
    });

    test('rejects malformed strings and impossible dates', () {
      for (final value in ['2026-2-07', '07-12-2026', '2026/12/07', '']) {
        expect(() => LocalDate.parse(value), throwsFormatException);
      }
      expect(
        () => LocalDate.parse('2026-02-30'),
        throwsA(isA<ModelValidationException>()),
      );
      expect(
        () => LocalDate(2026, 13, 1),
        throwsA(isA<ModelValidationException>()),
      );
      expect(LocalDate(2028, 2, 29).day, 29);
      expect(
        () => LocalDate(2026, 2, 29),
        throwsA(isA<ModelValidationException>()),
      );
    });

    test('computes the ISO weekday', () {
      expect(LocalDate(2026, 12, 7).isoWeekday, DateTime.monday);
      expect(LocalDate(2026, 12, 13).isoWeekday, DateTime.sunday);
    });

    test('adds calendar days across months, years and DST dates', () {
      expect(LocalDate(2026, 12, 30).addDays(3), LocalDate(2027, 1, 2));
      expect(LocalDate(2026, 3, 1).addDays(-1), LocalDate(2026, 2, 28));
      // Last Friday of April: Egypt's DST start; a date is still one day.
      expect(LocalDate(2026, 4, 24).addDays(1), LocalDate(2026, 4, 25));
      expect(LocalDate(2026, 12, 7).daysUntil(LocalDate(2026, 12, 14)), 7);
    });

    test('takes the wall-clock date of a DateTime and orders dates', () {
      expect(
        LocalDate.fromDateTime(DateTime(2026, 12, 7, 23, 59)),
        LocalDate(2026, 12, 7),
      );
      final dates = [LocalDate(2026, 12, 8), LocalDate(2026, 1, 9)]..sort();
      expect(dates.first, LocalDate(2026, 1, 9));
      expect(LocalDate(2026, 1, 9).isBefore(LocalDate(2026, 12, 8)), isTrue);
    });

    test('works as a map key', () {
      final map = {LocalDate(2026, 12, 7): 'override'};

      expect(map[LocalDate.parse('2026-12-07')], 'override');
    });
  });

  group('MinuteRange', () {
    test('round-trips the stored map and prints wall-clock time', () {
      final range = MinuteRange(540, 630);

      expect(range.toMap(), {'startMinute': 540, 'endMinute': 630});
      expect(MinuteRange.fromMap(range.toMap()), range);
      expect(range.durationMinutes, 90);
      expect(range.toString(), '09:00–10:30');
    });

    test('accepts a range ending at midnight and rejects invalid ones', () {
      expect(MinuteRange(1380, 1440).endMinute, minutesPerDay);
      for (final (start, end) in [
        (600, 600),
        (630, 540),
        (-1, 30),
        (0, 1441),
      ]) {
        expect(
          () => MinuteRange(start, end),
          throwsA(isA<ModelValidationException>()),
          reason: '[$start, $end) must be rejected',
        );
      }
    });

    test('overlap ignores ranges that only touch', () {
      expect(MinuteRange(540, 600).overlaps(MinuteRange(570, 630)), isTrue);
      expect(MinuteRange(540, 600).overlaps(MinuteRange(600, 660)), isFalse);
    });

    test('normalize sorts and merges overlapping and touching ranges', () {
      final normalized = MinuteRange.normalize([
        MinuteRange(720, 780),
        MinuteRange(540, 600),
        MinuteRange(570, 660),
        MinuteRange(660, 690),
        MinuteRange(900, 960),
        MinuteRange(910, 920),
      ]);

      expect(normalized, [
        MinuteRange(540, 690),
        MinuteRange(720, 780),
        MinuteRange(900, 960),
      ]);
      expect(MinuteRange.normalize(const []), isEmpty);
    });

    test('rejects malformed stored ranges', () {
      expect(
        () => MinuteRange.fromMap({'startMinute': '540', 'endMinute': 600}),
        throwsFormatException,
      );
      expect(() => readMinuteRanges('9-10', 'slots'), throwsFormatException);
      expect(() => readMinuteRanges([540], 'slots'), throwsFormatException);
    });
  });
}
