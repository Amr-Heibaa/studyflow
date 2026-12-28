// SF-014 (SFP-18): pure timetable rules. No Flutter or Firebase.

import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/calendar/domain/timetable.dart';
import 'package:studyflow/features/planner/presentation/planner_class_input.dart';
import 'package:studyflow/models/models.dart';

import '../models/calendar_fixtures.dart';
import '../models/model_fixtures.dart';

TimetableClass _class(
  String id, {
  int day = DateTime.monday,
  required int start,
  required int end,
  String courseId = 'course-1',
}) => buildTimetableClass(
  id: id,
  dayOfWeek: day,
  startMinute: start,
  endMinute: end,
).copyWith(courseId: courseId);

void main() {
  group('classesOverlap / findClassConflict', () {
    final monday = _class('a', start: 600, end: 690); // Mon 10:00–11:30

    test('same weekday and overlapping minutes conflict', () {
      final candidate = _class('new', start: 660, end: 750);
      expect(classesOverlap(candidate, monday), isTrue);
      expect(findClassConflict(candidate, [monday]), monday);
    });

    test('back-to-back classes do not conflict', () {
      expect(
        findClassConflict(_class('new', start: 690, end: 780), [monday]),
        isNull,
      );
      expect(
        findClassConflict(_class('new', start: 540, end: 600), [monday]),
        isNull,
      );
    });

    test('a class inside or around another conflicts', () {
      expect(
        findClassConflict(_class('new', start: 620, end: 650), [monday]),
        monday,
      );
      expect(
        findClassConflict(_class('new', start: 0, end: 1440), [monday]),
        monday,
      );
    });

    test('another weekday never conflicts', () {
      expect(
        findClassConflict(
          _class('new', day: DateTime.tuesday, start: 600, end: 690),
          [monday],
        ),
        isNull,
      );
    });

    test('editing a class does not conflict with its own old version', () {
      final moved = monday.copyWith(startMinute: 630, endMinute: 720);
      expect(findClassConflict(moved, [monday]), isNull);
    });

    test('classes of archived courses are ignored when active IDs are '
        'given', () {
      final archived = _class('b', start: 600, end: 690, courseId: 'old');
      final candidate = _class('new', start: 600, end: 690);
      expect(findClassConflict(candidate, [archived]), archived);
      expect(
        findClassConflict(candidate, [archived], activeCourseIds: {'course-1'}),
        isNull,
      );
    });

    test('the earliest clash is reported', () {
      final late = _class('z', start: 720, end: 780);
      final early = _class('y', start: 600, end: 660);
      expect(
        findClassConflict(_class('new', start: 540, end: 800), [late, early]),
        early,
      );
    });
  });

  group('classesOn', () {
    test('recurring classes follow the local weekday of each date', () {
      final mon = _class('m', start: 600, end: 690);
      final wed = _class('w', day: DateTime.wednesday, start: 540, end: 600);
      final sun = _class('s', day: DateTime.sunday, start: 60, end: 120);
      final all = [sun, wed, mon];

      // 2026-12-14 is a Monday, 2026-12-20 a Sunday.
      expect(classesOn(LocalDate(2026, 12, 14), all), [mon]);
      expect(classesOn(LocalDate(2026, 12, 21), all), [mon], reason: 'weekly');
      expect(classesOn(LocalDate(2026, 12, 16), all), [wed]);
      expect(classesOn(LocalDate(2026, 12, 20), all), [sun]);
      expect(classesOn(LocalDate(2026, 12, 15), all), isEmpty);
    });

    test('classes on one day come in start order', () {
      final late = _class('a', start: 900, end: 960);
      final early = _class('b', start: 480, end: 540);
      expect(classesOn(LocalDate(2026, 12, 14), [late, early]), [early, late]);
    });

    test('the week is listed from Saturday to Friday', () {
      final week = [
        for (var day = 1; day <= 7; day++)
          _class('$day', day: day, start: 540, end: 600),
      ]..sort(compareClasses);
      expect(week.map((c) => c.dayOfWeek), [6, 7, 1, 2, 3, 4, 5]);
    });
  });

  group('ClassFormRules', () {
    test('end must be after start', () {
      expect(
        ClassFormRules.duration(600, 600),
        'End time must be after start time.',
      );
      expect(
        ClassFormRules.duration(600, 540),
        'End time must be after start time.',
      );
    });

    test('classes last at least 30 minutes', () {
      expect(
        ClassFormRules.duration(600, 629),
        'Classes must be at least 30 minutes.',
      );
      expect(ClassFormRules.duration(600, 630), isNull);
      expect(ClassFormRules.duration(1380, 1440), isNull, reason: 'midnight');
    });

    test('location is optional and limited to 100 characters', () {
      expect(ClassFormRules.location(null), isNull);
      expect(ClassFormRules.location('   '), isNull);
      expect(ClassFormRules.location('a' * 100), isNull);
      expect(ClassFormRules.location('a' * 101), 'Use at most 100 characters.');
    });
  });

  test('describeConflict names the course, type, weekday and time', () {
    expect(
      describeConflict(
        _class('a', start: 600, end: 690),
        courseName: 'CSC422',
        dayName: 'Monday',
      ),
      'Conflicts with CSC422 lecture (every Monday, 10:00–11:30). Pick '
      'another time or day.',
    );
  });

  test('labels', () {
    expect(classTypeLabel(TimetableClassType.tutorial), 'Tutorial');
    expect(courseLabel(buildCourse()), 'TEST-101');
    expect(isoWeekdayShortNames[7], 'Sun');
  });

  test('planner class slots keep weekday and local minutes', () {
    final slots = toClassSlots([
      _class('a', day: DateTime.thursday, start: 600, end: 690),
    ]);
    expect(slots.single.id, 'a');
    expect(slots.single.dayOfWeek, DateTime.thursday);
    expect(slots.single.time, MinuteRange(600, 690));
  });
}
