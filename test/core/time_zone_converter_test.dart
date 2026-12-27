import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  test('Cairo uses its IANA winter and summer offsets', () {
    final winter = TimeZoneConverter.utcToLocal(
      DateTime.utc(2026, 1, 15, 10),
      'Africa/Cairo',
    );
    final summer = TimeZoneConverter.utcToLocal(
      DateTime.utc(2026, 7, 15, 10),
      'Africa/Cairo',
    );

    expect(winter.hour, 12);
    expect(winter.timeZoneOffset, const Duration(hours: 2));
    expect(summer.hour, 13);
    expect(summer.timeZoneOffset, const Duration(hours: 3));
  });

  test('local and UTC values round-trip in the profile zone', () {
    final utc = TimeZoneConverter.localToUtc(
      timeZoneId: 'Africa/Cairo',
      year: 2026,
      month: 12,
      day: 12,
      hour: 18,
      minute: 45,
    );
    final local = TimeZoneConverter.utcToLocal(utc, 'Africa/Cairo');

    expect(utc, DateTime.utc(2026, 12, 12, 16, 45));
    expect(
      [local.year, local.month, local.day, local.hour, local.minute],
      [2026, 12, 12, 18, 45],
    );
  });

  test('conversion follows the profile zone, not the device zone', () {
    final instant = DateTime.utc(2026, 7, 15, 21, 30);
    final cairo = TimeZoneConverter.utcToLocal(instant, 'Africa/Cairo');
    final newYork = TimeZoneConverter.utcToLocal(instant, 'America/New_York');

    expect([cairo.day, cairo.hour, cairo.minute], [16, 0, 30]);
    expect([newYork.day, newYork.hour, newYork.minute], [15, 17, 30]);
  });

  test('UTC conversion crosses the local calendar boundary correctly', () {
    final local = TimeZoneConverter.utcToLocal(
      DateTime.utc(2026, 12, 31, 22, 30),
      'Africa/Cairo',
    );

    expect(
      [local.year, local.month, local.day, local.hour, local.minute],
      [2027, 1, 1, 0, 30],
    );
  });

  test('rejects a nonexistent DST wall-clock time', () {
    expect(
      () => TimeZoneConverter.localToUtc(
        timeZoneId: 'America/New_York',
        year: 2026,
        month: 3,
        day: 8,
        hour: 2,
        minute: 30,
      ),
      throwsA(isA<NonexistentLocalTimeException>()),
    );
  });

  test('rejects an ambiguous DST wall-clock time with both candidates', () {
    expect(
      () => TimeZoneConverter.localToUtc(
        timeZoneId: 'America/New_York',
        year: 2026,
        month: 11,
        day: 1,
        hour: 1,
        minute: 30,
      ),
      throwsA(
        isA<AmbiguousLocalTimeException>().having(
          (error) => error.candidateInstants.length,
          'candidate count',
          2,
        ),
      ),
    );
  });

  test('UTC is known and has no offset', () {
    expect(TimeZoneConverter.isKnown('UTC'), isTrue);
    final instant = DateTime.utc(2026, 7, 1, 23, 30);
    final local = TimeZoneConverter.utcToLocal(instant, 'UTC');
    expect((local.day, local.hour, local.minute), (1, 23, 30));
    expect(
      TimeZoneConverter.localToUtc(
        timeZoneId: 'UTC',
        year: 2026,
        month: 7,
        day: 1,
        hour: 23,
        minute: 30,
      ),
      instant,
    );
  });

  test('knows only zones it can convert', () {
    expect(TimeZoneConverter.isKnown('Africa/Cairo'), isTrue);
    for (final zone in ['', 'Africa/Cairoo', 'Asia/Calcutta']) {
      expect(TimeZoneConverter.isKnown(zone), isFalse, reason: zone);
    }
  });

  test('rejects invalid IANA identifiers without a fallback', () {
    expect(
      () => TimeZoneConverter.utcToLocal(DateTime.utc(2026), 'Not/A_Real_Zone'),
      throwsA(isA<InvalidTimeZoneException>()),
    );
  });
}
