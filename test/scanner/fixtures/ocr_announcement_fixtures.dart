import 'package:studyflow/models/models.dart';

/// What the single-task parser (SF-021) should conclude about the deadline.
enum DeadlineExpectation {
  /// Date and time are both written clearly.
  clear,

  /// The date is clear but no time is written; the time stays empty for the
  /// student to fill in.
  dateOnly,

  /// No deadline is written at all; the field stays empty.
  absent,

  /// Something deadline-like is written but cannot be read without guessing
  /// (relative wording, no year, day/month order, two dates, OCR noise). The
  /// parser leaves the field empty and flags it for review; it never guesses.
  ambiguous,
}

/// One English announcement as OCR could return it, plus what parsing it
/// should produce. Parsed values are suggestions only: the student always
/// reviews them before saving (D-027).
final class OcrAnnouncementFixture {
  const OcrAnnouncementFixture({
    required this.name,
    required this.text,
    required this.deadline,
    this.expectedTitle,
    this.expectedType,
    this.expectedDeadline,
  });

  final String name;

  /// Raw recognized text, including line breaks.
  final String text;
  final DeadlineExpectation deadline;

  /// Expected title suggestion, or `null` when none can be found.
  final String? expectedTitle;

  /// Expected task type suggestion, or `null` when the text does not say.
  final AcademicTaskType? expectedType;

  /// Local wall-clock deadline in the student's time zone. Only the date part
  /// matters for [DeadlineExpectation.dateOnly]; `null` for absent/ambiguous.
  final DateTime? expectedDeadline;
}

/// Sample announcements for the scanner parser and its tests.
final ocrAnnouncementFixtures = List<OcrAnnouncementFixture>.unmodifiable([
  // Clear deadlines.
  OcrAnnouncementFixture(
    name: 'assignment_numeric_date_and_time',
    text:
        'CS305 Mobile Application Development\n'
        'Assignment 2: Firebase Login Screen\n'
        'Deadline: 15/12/2026 11:59 PM\n'
        'Submit on Moodle.',
    deadline: DeadlineExpectation.clear,
    expectedTitle: 'Assignment 2: Firebase Login Screen',
    expectedType: AcademicTaskType.assignment,
    expectedDeadline: _dec2026(15, 23, 59),
  ),
  OcrAnnouncementFixture(
    name: 'quiz_month_name_date_and_time',
    text:
        'Quiz 3 will be held on Sunday, 20 December 2026 at 10:00 AM '
        'in Hall B.',
    deadline: DeadlineExpectation.clear,
    expectedTitle: 'Quiz 3',
    expectedType: AcademicTaskType.quiz,
    expectedDeadline: _dec2026(20, 10, 0),
  ),
  OcrAnnouncementFixture(
    name: 'project_iso_date_24h_time',
    text: 'Project Milestone 1 due 2026-12-18 17:00',
    deadline: DeadlineExpectation.clear,
    expectedTitle: 'Project Milestone 1',
    expectedType: AcademicTaskType.project,
    expectedDeadline: _dec2026(18, 17, 0),
  ),

  // Date only.
  OcrAnnouncementFixture(
    name: 'lab_report_date_without_time',
    text: 'Lab report 4 due 17 Dec 2026.',
    deadline: DeadlineExpectation.dateOnly,
    expectedTitle: 'Lab report 4',
    expectedType: AcademicTaskType.assignment,
    expectedDeadline: _dec2026(17, 0, 0),
  ),

  // Absent deadlines.
  const OcrAnnouncementFixture(
    name: 'reading_reminder_no_deadline',
    text: 'Reminder: read chapter 4 before the next lecture.',
    deadline: DeadlineExpectation.absent,
    expectedTitle: 'Read chapter 4',
    expectedType: AcademicTaskType.revision,
  ),
  const OcrAnnouncementFixture(
    name: 'team_forming_no_deadline',
    text: 'Please form your project teams of 5 students.',
    deadline: DeadlineExpectation.absent,
    expectedTitle: 'Form project teams',
    expectedType: AcademicTaskType.project,
  ),

  // Ambiguous deadlines.
  const OcrAnnouncementFixture(
    name: 'relative_next_week',
    text: 'Quiz next week on chapters 5-6.',
    deadline: DeadlineExpectation.ambiguous,
    expectedTitle: 'Quiz on chapters 5-6',
    expectedType: AcademicTaskType.quiz,
  ),
  const OcrAnnouncementFixture(
    name: 'numeric_date_without_year_or_order',
    text: 'Assignment 3 due 05/06',
    deadline: DeadlineExpectation.ambiguous,
    expectedTitle: 'Assignment 3',
    expectedType: AcademicTaskType.assignment,
  ),
  const OcrAnnouncementFixture(
    name: 'two_candidate_dates',
    text: 'Midterm exam on 14 Dec or 16 Dec 2026 (to be confirmed).',
    deadline: DeadlineExpectation.ambiguous,
    expectedTitle: 'Midterm exam',
    expectedType: AcademicTaskType.exam,
  ),
  const OcrAnnouncementFixture(
    name: 'ocr_noise_letters_instead_of_digits',
    text: 'ASSIGNMENT 1\nDue: 1O Dec 2O26 11:59 PM',
    deadline: DeadlineExpectation.ambiguous,
    expectedTitle: 'ASSIGNMENT 1',
    expectedType: AcademicTaskType.assignment,
  ),

  // Nothing usable.
  const OcrAnnouncementFixture(
    name: 'empty_result',
    text: '',
    deadline: DeadlineExpectation.absent,
  ),
  const OcrAnnouncementFixture(
    name: 'unreadable_symbols',
    text: '@@ ### ~~ |||',
    deadline: DeadlineExpectation.absent,
  ),
]);

DateTime _dec2026(int day, int hour, int minute) =>
    DateTime(2026, 12, day, hour, minute);
