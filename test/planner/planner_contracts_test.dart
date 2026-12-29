// Tests for the planner classes and test data.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/planner/domain/planner_input.dart';
import 'package:studyflow/features/planner/domain/time_slot.dart';
import 'package:studyflow/models/user_settings.dart';

import 'fixtures/planner_fixtures.dart';

void main() {
  // The planner must stay pure Dart.
  test('planner domain and models have no Flutter/Firebase/IO imports', () {
    final forbidden = RegExp(
      r"""import\s+['"](package:flutter|package:material_ui|package:firebase|package:cloud_firestore|dart:io|dart:ui)""",
    );
    final files = [
      ...Directory('lib/features/planner/domain').listSync(recursive: true),
      ...Directory('lib/models').listSync(recursive: true),
    ].whereType<File>().where((f) => f.path.endsWith('.dart'));

    for (final file in files) {
      expect(
        forbidden.hasMatch(file.readAsStringSync()),
        isFalse,
        reason: '${file.path} imports a forbidden package',
      );
    }
  });

  // Check that the test data is correct.
  group('fixtures cover the required scenarios', () {
    test('pinned: one valid, one in the past, one clashing with a class', () {
      final input = pinnedFixture();
      final past = input.pinned.firstWhere((s) => s.id == 'pin-past');
      final clash = input.pinned.firstWhere((s) => s.id == 'pin-class-clash');
      final lecture = input.classes.single;

      expect(past.startAt.isBefore(input.now), isTrue);
      expect(clash.startAt.weekday, lecture.dayOfWeek);
      expect(
        lecture.time
            .on(LocalDate.fromDateTime(clash.startAt))
            .overlaps(TimeSlot(clash.startAt, clash.endAt)),
        isTrue,
      );
    });

    test('deadline: quiz due within 48h and tomorrow is blocked', () {
      final input = imminentDeadlineFixture();
      final quiz = input.tasks.firstWhere((t) => t.id == 'quiz');

      expect(quiz.deadline.difference(input.now).inHours, lessThan(48));
      expect(input.overrides[LocalDate(2026, 12, 8)]!.availableSlots, isEmpty);
    });

    test('shortage: needed minutes exceed free time before deadline', () {
      // Free 18:00–19:00 today and tomorrow = 120 min before the deadline.
      expect(shortageFixture().tasks.single.remainingMinutes, greaterThan(120));
    });
  });

  // Shared models are written once and used everywhere.
  group('shared contracts (SF-008 reconciliation, D-029)', () {
    test('LocalDate and MinuteRange are declared only in lib/models', () {
      final declaration = RegExp(r'\bclass\s+(LocalDate|MinuteRange)\b');
      final offenders = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => declaration.hasMatch(f.readAsStringSync()))
          .map((f) => f.path.replaceAll(r'\', '/'))
          .toList();

      expect(
        offenders,
        unorderedEquals([
          'lib/models/local_date.dart',
          'lib/models/minute_range.dart',
        ]),
      );
    });

    test('StudyPreferences is a view of UserSettings', () {
      final settings = UserSettings.defaults(
        updatedAt: DateTime.utc(2026, 12, 7),
      ).copyWith(sessionMinutes: 45, breakMinutes: 5, dailyLimitMinutes: 180);
      final prefs = StudyPreferences.fromSettings(settings);

      expect(prefs.sessionMinutes, 45);
      expect(prefs.breakMinutes, 5);
      expect(prefs.dailyLimitMinutes, 180);

      const defaults = StudyPreferences();
      expect(defaults.sessionMinutes, UserSettings.defaultSessionMinutes);
      expect(defaults.breakMinutes, UserSettings.defaultBreakMinutes);
      expect(defaults.dailyLimitMinutes, UserSettings.defaultDailyLimitMinutes);
    });
  });
}
