import 'package:flutter_test/flutter_test.dart';

import 'fixtures/ocr_announcement_fixtures.dart';

void main() {
  group('OCR announcement fixtures', () {
    test('cover every deadline case', () {
      final cases = ocrAnnouncementFixtures.map((f) => f.deadline).toSet();

      expect(cases, DeadlineExpectation.values.toSet());
    });

    test('have unique names', () {
      final names = ocrAnnouncementFixtures.map((f) => f.name).toList();

      expect(names.toSet(), hasLength(names.length));
    });

    test('only clear and date-only cases carry an expected deadline', () {
      for (final fixture in ocrAnnouncementFixtures) {
        final hasDeadline = fixture.expectedDeadline != null;
        final shouldHave =
            fixture.deadline == DeadlineExpectation.clear ||
            fixture.deadline == DeadlineExpectation.dateOnly;

        expect(hasDeadline, shouldHave, reason: fixture.name);
        if (hasDeadline) {
          expect(fixture.expectedDeadline!.isUtc, isFalse, reason: 'local');
        }
      }
    });

    test('include unreadable input with no suggestions', () {
      final unreadable = ocrAnnouncementFixtures.where(
        (f) => f.expectedTitle == null,
      );

      expect(unreadable, isNotEmpty);
      for (final fixture in unreadable) {
        expect(fixture.expectedType, isNull, reason: fixture.name);
        expect(fixture.deadline, DeadlineExpectation.absent);
      }
    });

    test('are plain English text', () {
      final ascii = RegExp(r'^[\x09\x0A\x0D\x20-\x7E]*$');
      for (final fixture in ocrAnnouncementFixtures) {
        expect(ascii.hasMatch(fixture.text), isTrue, reason: fixture.name);
      }
    });
  });
}
