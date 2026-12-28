import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/scanner/domain/announcement_parser.dart';
import 'package:studyflow/models/models.dart';

import 'fixtures/ocr_announcement_fixtures.dart';

Course _course(String id, String name, {String? code, bool archived = false}) =>
    Course(
      id: id,
      name: name,
      code: code,
      difficulty: CourseDifficulty.medium,
      color: '#635BDB',
      isArchived: archived,
      createdAt: DateTime.utc(2026, 12),
      updatedAt: DateTime.utc(2026, 12),
      archivedAt: archived ? DateTime.utc(2026, 12) : null,
    );

final _mobile = _course(
  'mobile',
  'Mobile Application Development',
  code: 'CS305',
);
final _databases = _course('databases', 'Databases', code: 'CS210');
final _programming = _course('programming', 'Programming', code: 'CS101');

ParsedAnnouncement _parse(String text, [List<Course> courses = const []]) =>
    parseAnnouncement(text, courses: courses);

void main() {
  group('approved SFP-10 fixtures', () {
    for (final fixture in ocrAnnouncementFixtures) {
      test(fixture.name, () {
        final draft = _parse(fixture.text);

        expect(draft.title.value, fixture.expectedTitle);
        expect(draft.type.value, fixture.expectedType);
        expect(draft.hasMultipleTasks, isFalse);
        final expected = fixture.expectedDeadline;
        switch (fixture.deadline) {
          case DeadlineExpectation.clear:
            expect(draft.date.value, LocalDate.fromDateTime(expected!));
            expect(
              draft.minuteOfDay.value,
              expected.hour * 60 + expected.minute,
            );
          case DeadlineExpectation.dateOnly:
            expect(draft.date.value, LocalDate.fromDateTime(expected!));
            expect(draft.minuteOfDay.issue, FieldIssue.missing);
          case DeadlineExpectation.absent:
            expect(draft.date.issue, FieldIssue.missing);
            expect(draft.minuteOfDay.issue, FieldIssue.missing);
          case DeadlineExpectation.ambiguous:
            expect(draft.date.value, isNull);
            expect(draft.date.issue, FieldIssue.ambiguous);
        }
      });
    }
  });

  test('reads every field of a complete announcement', () {
    final draft = _parse(
      'CS305 Mobile Application Development\n'
      'Assignment 2: Firebase Login Screen\n'
      'Deadline: 15/12/2026 11:59 PM\n'
      'Work in pairs.\n'
      'Submit on Moodle.',
      [_mobile, _databases],
    );

    expect(draft.courseId.value, 'mobile');
    expect(draft.title.value, 'Assignment 2: Firebase Login Screen');
    expect(draft.type.value, AcademicTaskType.assignment);
    expect(draft.date.value, LocalDate(2026, 12, 15));
    expect(draft.minuteOfDay.value, 23 * 60 + 59);
    expect(draft.description.value, 'Work in pairs.\nSubmit on Moodle.');
  });

  group('course', () {
    test('matches a code written with a space or hyphen', () {
      for (final code in ['CS305', 'CS 305', 'cs-305']) {
        final draft = _parse('$code Quiz 1 due 20 Dec 2026', [
          _mobile,
          _databases,
        ]);
        expect(draft.courseId.value, 'mobile', reason: code);
        expect(draft.title.value, 'Quiz 1', reason: code);
      }
    });

    test('matches a full course name', () {
      final draft = _parse('Quiz 3 in Databases on 20 December 2026', [
        _mobile,
        _databases,
      ]);
      expect(draft.courseId.value, 'databases');
    });

    test('leaves an unknown course unresolved and names its code', () {
      final draft = _parse('MATH210 Linear Algebra\nQuiz 1', [_mobile]);
      expect(draft.courseId.value, isNull);
      expect(draft.courseId.issue, FieldIssue.missing);
      expect(draft.unknownCourseCode, 'MATH210');
      expect(draft.title.value, 'Quiz 1');
    });

    test('asks the student when several courses match', () {
      final twin = _course('twin', 'Databases', code: 'CS211');
      final draft = _parse('Databases\nQuiz 1', [_databases, twin]);
      expect(draft.courseId.value, isNull);
      expect(draft.courseId.issue, FieldIssue.ambiguous);
      expect(draft.courseId.candidates, ['databases', 'twin']);
    });

    test('a code and the name of another course contradict each other', () {
      final draft = _parse('CS305 Databases\nQuiz 1', [_mobile, _databases]);
      expect(draft.courseId.issue, FieldIssue.ambiguous);
      expect(
        draft.courseId.candidates,
        unorderedEquals(['mobile', 'databases']),
      );
    });

    test('a known name next to an unknown code is not selected', () {
      final draft = _parse('CS999 Databases\nQuiz 1', [_databases]);
      expect(draft.courseId.issue, FieldIssue.ambiguous);
      expect(draft.courseId.candidates, ['databases']);
    });

    test('part of a longer course name is never selected', () {
      for (final name in [
        'Advanced Programming',
        'Programming Fundamentals',
        'Programming 2',
        'Programming II',
      ]) {
        final draft = _parse('$name\nQuiz 1 due 20 Dec 2026', [_programming]);
        expect(draft.courseId.value, isNull, reason: name);
        expect(draft.courseId.issue, FieldIssue.ambiguous, reason: name);
      }
    });

    test('prefers the longer of two overlapping course names', () {
      final advanced = _course('advanced', 'Advanced Programming');
      final draft = _parse('Advanced Programming\nQuiz 1', [
        _programming,
        advanced,
      ]);
      expect(draft.courseId.value, 'advanced');
    });

    test('reads a course name that starts a line and wraps to the next', () {
      final algebra = _course('algebra', 'Linear Algebra');
      final draft = _parse(
        'Linear\nAlgebra\nAssignment 2\nDue: 10 January 2027 at 11:59 PM',
        [algebra],
      );

      expect(draft.courseId.value, 'algebra');
      expect(draft.title.value, 'Assignment 2');
      expect(draft.type.value, AcademicTaskType.assignment);
      expect(draft.date.value, LocalDate(2027, 1, 10));
      expect(draft.minuteOfDay.value, 23 * 60 + 59);
      expect(draft.description.issue, FieldIssue.missing);
    });

    test('keeps the task written after a wrapped course name', () {
      final draft = _parse(
        'Course: Mobile\nApplication\nDevelopment - Quiz 3\n'
        'Due: 10 January 2027 at 9:00 AM',
        [_mobile],
      );

      expect(draft.courseId.value, 'mobile');
      expect(draft.title.value, 'Quiz 3');
      expect(draft.type.value, AcademicTaskType.quiz);
      expect(draft.description.issue, FieldIssue.missing);
    });

    test('a course name that wraps inside a sentence changes nothing', () {
      final algebra = _course('algebra', 'Linear Algebra');
      final draft = _parse(
        'Submit Assignment 2 for Linear\nAlgebra\n'
        'Due: 10 January 2027 at 11:59 PM',
        [algebra],
      );

      expect(draft.courseId.value, 'algebra');
      expect(draft.type.value, AcademicTaskType.assignment);
    });

    test('ignores a course name used as an ordinary word', () {
      final draft = _parse('Quiz 1: comparing databases', [_databases]);
      expect(draft.courseId.issue, FieldIssue.missing);
    });

    test('never matches an archived course', () {
      final archived = _course(
        'old',
        'Databases',
        code: 'CS210',
        archived: true,
      );
      expect(
        _parse('CS210 Databases\nQuiz 1', [archived]).courseId.value,
        null,
      );
    });

    test('a misread code is not corrected', () {
      expect(_parse('CS3O5\nQuiz 1', [_mobile]).courseId.value, isNull);
    });
  });

  group('deadline date', () {
    ParsedField<LocalDate> date(String text) => _parse(text).date;

    test('reads the supported formats', () {
      for (final text in [
        'Assignment 1 due 15 December 2026',
        'Assignment 1 due Dec 15, 2026',
        'Assignment 1 due December 15th 2026',
        'Assignment 1 due 15th of Dec. 2026',
        'Assignment 1 due 2026-12-15',
        'Assignment 1 due 15/12/2026',
        'Assignment 1 due 12/15/2026',
        'Assignment 1 due 15.12.2026',
        'Assignment 1 due Tuesday, 15 December 2026',
        'Assignment 1\nDeadline:\n15 December 2026',
        'Quiz 1 will be held on Tuesday, 15\nDecember 2026',
      ]) {
        expect(date(text).value, LocalDate(2026, 12, 15), reason: text);
      }
    });

    test('day and month order is not guessed', () {
      expect(date('Quiz 1 due 05/06/2026').issue, FieldIssue.ambiguous);
      expect(date('Quiz 1 due 06/06/2026').value, LocalDate(2026, 6, 6));
    });

    test('a missing or short year is not completed', () {
      for (final text in [
        'Quiz 1 due 15 December',
        'Quiz 1 due December 15',
        'Quiz 1 due 15/12',
        'Quiz 1 due 15/12/26',
      ]) {
        expect(date(text).value, isNull, reason: text);
        expect(date(text).issue, FieldIssue.ambiguous, reason: text);
      }
    });

    test('impossible dates are invalid', () {
      for (final text in [
        'Quiz 1 due 31 February 2026',
        'Quiz 1 due 31/02/2026',
        'Quiz 1 due 45/13/2026',
        'Quiz 1 due 2026-13-01',
      ]) {
        expect(date(text).value, isNull, reason: text);
        expect(date(text).issue, FieldIssue.invalid, reason: text);
      }
    });

    test('a weekday that contradicts the date is flagged', () {
      expect(
        date('Quiz 1 on Monday, 15 December 2026').issue,
        FieldIssue.ambiguous,
      );
    });

    test('relative wording is flagged', () {
      for (final text in [
        'Quiz 1 tomorrow',
        'Assignment 1 due next Sunday',
        'Assignment 1 due on Thursday',
        'Assignment 1 due by the end of the week',
      ]) {
        expect(date(text).issue, FieldIssue.ambiguous, reason: text);
      }
    });

    test('ranges and changed deadlines are flagged', () {
      for (final text in [
        'Midterm exam 15-17 December 2026',
        'Midterm exam December 15-17, 2026',
        'Assignment 1 deadline extended from 10 Dec 2026 to 15 Dec 2026',
        'Assignment 1 due 10 Dec 2026\nLate submissions until 15 Dec 2026',
      ]) {
        expect(date(text).value, isNull, reason: text);
        expect(date(text).issue, FieldIssue.ambiguous, reason: text);
      }
    });

    test('a publication date is not the deadline', () {
      expect(
        date('Posted: 1 Dec 2026\nAssignment 1 due 15 Dec 2026').value,
        LocalDate(2026, 12, 15),
      );
      expect(
        date('Posted: 1 Dec 2026\nAssignment 1').issue,
        FieldIssue.missing,
      );
    });

    test('a date without deadline wording is flagged, not used', () {
      final field = date('Assignment 1\nThe lecture of 3 Dec 2026 moved.');
      expect(field.value, isNull);
      expect(field.issue, FieldIssue.ambiguous);
    });
  });

  group('deadline time', () {
    ParsedField<int> time(String text) => _parse(text).minuteOfDay;

    test('reads explicit times', () {
      const cases = {
        '11:59 PM': 23 * 60 + 59,
        '11:59pm': 23 * 60 + 59,
        '11 : 59 p.m.': 23 * 60 + 59,
        '12:00 AM': 0,
        '12 PM': 12 * 60,
        '5 pm': 17 * 60,
        '17:00': 17 * 60,
        '00:30': 30,
        'noon': 12 * 60,
      };
      cases.forEach((text, minutes) {
        expect(
          time('Quiz 1 due 15 Dec 2026 at $text').value,
          minutes,
          reason: text,
        );
      });
    });

    test('reads a labelled time on the next line', () {
      expect(time('Quiz 1\nDate: 15 Dec 2026\nTime: 10:00 AM').value, 10 * 60);
    });

    test('morning or evening is not guessed', () {
      expect(
        time('Quiz 1 due 15 Dec 2026 at 5:00').issue,
        FieldIssue.ambiguous,
      );
      expect(
        time('Quiz 1 due 15 Dec 2026 at midnight').issue,
        FieldIssue.ambiguous,
      );
    });

    test('two times are flagged', () {
      expect(
        time('Exam on 15 Dec 2026, 10:00 AM - 12:00 PM').issue,
        FieldIssue.ambiguous,
      );
    });

    test('impossible times are invalid', () {
      for (final text in ['25:00', '11:75 PM', '13:00 PM']) {
        expect(
          time('Quiz 1 due 15 Dec 2026 at $text').issue,
          FieldIssue.invalid,
          reason: text,
        );
      }
    });

    test('an unrelated time is not used', () {
      final field = time(
        'Assignment 1 due 15 Dec 2026.\nOffice hours: 2:00 PM',
      );
      expect(field.value, isNull);
      expect(field.issue, FieldIssue.ambiguous);
    });
  });

  group('title and type', () {
    test('a missing title is not invented', () {
      final draft = _parse('Deadline: 15 December 2026 17:00');
      expect(draft.title.value, isNull);
      expect(draft.title.issue, FieldIssue.missing);
      expect(draft.type.issue, FieldIssue.missing);
    });

    test('a title without a supported type leaves the type open', () {
      final draft = _parse('Title: Database normalization\nDue 15 Dec 2026');
      expect(draft.title.value, 'Database normalization');
      expect(draft.type.value, isNull);
      expect(draft.type.issue, FieldIssue.missing);
    });

    test('reads explicit types', () {
      const cases = {
        'Homework 3': AcademicTaskType.assignment,
        'Quiz 2': AcademicTaskType.quiz,
        'Final exam': AcademicTaskType.exam,
        'Course project': AcademicTaskType.project,
        'Type: Quiz\nTitle: Trees': AcademicTaskType.quiz,
      };
      cases.forEach((text, type) {
        expect(_parse(text).type.value, type, reason: text);
      });
    });

    test('the heading decides when a topic names another type', () {
      final draft = _parse('Assignment 2: Quiz app\nDue 15 Dec 2026');
      expect(draft.type.value, AcademicTaskType.assignment);
      expect(draft.title.value, 'Assignment 2: Quiz app');
      expect(draft.hasMultipleTasks, isFalse);
    });

    test('a course name does not supply the title or type', () {
      final course = _course('pm', 'Software Project Management');
      final draft = _parse('Software Project Management\nQuiz 1', [course]);
      expect(draft.title.value, 'Quiz 1');
      expect(draft.type.value, AcademicTaskType.quiz);
      expect(draft.courseId.value, 'pm');
    });

    test('keeps notices about a task out of its title', () {
      const cases = {
        'Please note that the deadline of Assignment 2 has been extended to '
                '20 December 2026.':
            'Assignment 2',
        'Quiz 2 postponed from 14 Dec 2026 to 21 Dec 2026': 'Quiz 2',
        'Quiz 1 results were published on 10 Dec 2026': 'Quiz 1',
        'Read pages 20 to 35 before Thursday.': 'Read pages 20 to 35',
      };
      cases.forEach((text, title) {
        expect(_parse(text).title.value, title, reason: text);
      });
    });

    test('reads the task out of an instruction', () {
      expect(
        _parse('Please submit Assignment 3 by 15 Dec 2026').title.value,
        'Assignment 3',
      );
    });
  });

  group('description', () {
    test('keeps instructions and their line breaks', () {
      final draft = _parse(
        'Assignment 1: Sorting\n'
        'Due 15 Dec 2026 5 pm\n'
        'Instructions: Implement merge sort.\n'
        '- Use Dart\n'
        '- Add tests',
      );
      expect(
        draft.description.value,
        'Implement merge sort.\n- Use Dart\n- Add tests',
      );
    });

    test('is missing when nothing else is written', () {
      expect(
        _parse('Assignment 1 due 15 Dec 2026').description.issue,
        FieldIssue.missing,
      );
    });
  });

  test('tolerates OCR whitespace, blank lines and typographic marks', () {
    final draft = _parse(
      '  CS305\u00A0 Mobile   Application Development \r\n\r\n\r\n'
      '\u2022 Assignment  2 :  Login  Screen\r\n'
      'Deadline :  15 / 12 / 2026   11 : 59  PM \r\n',
      [_mobile],
    );
    expect(draft.courseId.value, 'mobile');
    expect(draft.title.value, 'Assignment 2: Login Screen');
    expect(draft.date.value, LocalDate(2026, 12, 15));
    expect(draft.minuteOfDay.value, 23 * 60 + 59);
  });

  group('several tasks', () {
    for (final (name, text, titles) in [
      (
        'numbered headings',
        'Assignment 1: Sorting\nDue 10 Dec 2026\n'
            'Quiz 2: Trees\nOn 15 Dec 2026',
        ['Assignment 1: Sorting', 'Quiz 2: Trees'],
      ),
      (
        'same type, different numbers',
        'Assignment 1 due 10 Dec 2026\nAssignment 2 due 15 Dec 2026',
        ['Assignment 1', 'Assignment 2'],
      ),
      (
        'one sentence',
        'Assignment 1 and Quiz 2 are due 15 Dec 2026',
        ['Assignment 1', 'Quiz 2'],
      ),
      (
        'unnumbered with their own dates',
        'Midterm exam on 14 Dec 2026\nProject due 20 Dec 2026',
        ['Midterm exam', 'Project'],
      ),
    ]) {
      test(name, () {
        final draft = _parse(text);
        expect(draft.hasMultipleTasks, isTrue);
        expect(draft.taskChoices.map((choice) => choice.title), titles);
        expect(draft.title.value, isNull);
        expect(draft.title.issue, FieldIssue.ambiguous);
        expect(draft.type.value, isNull);
        expect(draft.date.value, isNull, reason: 'never paired with a task');
        expect(draft.date.issue, FieldIssue.ambiguous);
        expect(draft.minuteOfDay.value, isNull);
        expect(draft.description.value, isNull);
      });
    }

    test('mentioning the same task again is one task', () {
      final draft = _parse(
        'Assignment 2: Login\nDue 15 Dec 2026\n'
        'Assignment 2 is graded.\nAssignment files go on Moodle.',
      );
      expect(draft.hasMultipleTasks, isFalse);
      expect(draft.title.value, 'Assignment 2: Login');
    });
  });

  group('keeps the whole title when a word only looks like a cut-off', () {
    for (final topic in [
      'Common errors in SQL', // mon
      'Reviewed exercises', // wed
      'Grammar 2 rules', // mar 2
      'What is an operating system',
      'How databases are stored',
    ]) {
      test(topic, () {
        final parsed = parseAnnouncement(
          'Assignment 2: $topic\nDeadline: 15/01/2027 11:59 PM',
        );
        expect(parsed.title.value, 'Assignment 2: $topic');
      });
    }

    test('but still ends a question before its deadline', () {
      final parsed = parseAnnouncement(
        'Assignment 2: What is an OS due 15/01/2027 11:59 PM',
      );
      expect(parsed.title.value, 'Assignment 2: What is an OS');
    });
  });
}
