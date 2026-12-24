import '../../../models/academic_enums.dart';
import '../../../models/local_date.dart';

/// Why the parser gives no value for a field.
enum FieldIssue {
  /// The text does not mention it.
  missing,

  /// Something is written, but choosing one meaning would be a guess.
  ambiguous,

  /// Something is written that cannot be right, such as 31 February.
  invalid,
}

/// One value the text states explicitly, or the reason there is none.
final class ParsedField<T extends Object> {
  const ParsedField.found(T this.value) : issue = null, candidates = const [];

  const ParsedField.missing()
    : value = null,
      issue = FieldIssue.missing,
      candidates = const [];

  const ParsedField.ambiguous([this.candidates = const []])
    : value = null,
      issue = FieldIssue.ambiguous;

  const ParsedField.invalid()
    : value = null,
      issue = FieldIssue.invalid,
      candidates = const [];

  final T? value;

  /// `null` exactly when [value] is set.
  final FieldIssue? issue;

  /// Possible values the student can choose from; never chosen by the parser.
  final List<T> candidates;
}

/// One of several tasks named in the text.
typedef TaskChoice = ({String title, AcademicTaskType? type});

/// What an announcement states about one academic task (S20, SF-021).
///
/// Suggestions only: the student reviews them, and nothing here is saved.
/// Estimated duration and priority are absent on purpose, because only the
/// student can provide them.
final class ParsedAnnouncement {
  const ParsedAnnouncement({
    required this.title,
    required this.courseId,
    required this.type,
    required this.date,
    required this.minuteOfDay,
    required this.description,
    this.unknownCourseCode,
    this.taskChoices = const [],
  });

  final ParsedField<String> title;
  final ParsedField<String> courseId;
  final ParsedField<AcademicTaskType> type;

  /// Wall-clock deadline in the student's profile time zone, which the parser
  /// does not know. `TaskFormInput` converts it and rejects clock changes.
  final ParsedField<LocalDate> date;
  final ParsedField<int> minuteOfDay;
  final ParsedField<String> description;

  /// A course code in the text that belongs to none of the student's courses.
  final String? unknownCourseCode;

  /// The tasks found when the text names more than one; otherwise empty.
  final List<TaskChoice> taskChoices;

  bool get hasMultipleTasks => taskChoices.length > 1;
}
