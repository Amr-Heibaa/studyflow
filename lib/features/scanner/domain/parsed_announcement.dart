import '../../../models/academic_enums.dart';
import '../../../models/local_date.dart';

/// Why a field has no value.
enum FieldIssue { missing, ambiguous, invalid }

/// One value from the text, or the reason it is missing.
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

  final FieldIssue? issue;

  final List<T> candidates;
}

/// One of the tasks found in the text.
typedef TaskChoice = ({String title, AcademicTaskType? type});

/// The task details found in the text.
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

  final ParsedField<LocalDate> date;
  final ParsedField<int> minuteOfDay;
  final ParsedField<String> description;

  final String? unknownCourseCode;

  final List<TaskChoice> taskChoices;

  /// True if the text has more than one task.
  bool get hasMultipleTasks => taskChoices.length > 1;
}
