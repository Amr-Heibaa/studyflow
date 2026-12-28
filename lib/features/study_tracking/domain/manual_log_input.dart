import '../../../models/study_log.dart';

/// Form values of the manual study log screen (SF-022, S22) and their
/// validation. Pure Dart, so the rules are unit-tested without widgets.
final class ManualLogInput {
  const ManualLogInput({
    required this.courseId,
    required this.taskId,
    required this.minutesText,
    required this.daysAgo,
    this.notes = '',
    this.sessionId,
  });

  /// Shortest and longest single log, in minutes (V1.2 prototype bounds use
  /// an upper limit of 600; the lower bound is the contract's "> 0").
  static const minMinutes = 1;
  static const maxMinutes = StudyLog.maxManualMinutes;

  /// How far back a manual log may be dated (today plus six days).
  static const maxDaysAgo = 6;

  final String? courseId;
  final String? taskId;
  final String minutesText;

  /// 0 = today, 1 = yesterday, … up to [maxDaysAgo].
  final int daysAgo;
  final String notes;

  /// The planned session this log completes (SF-028), or `null`.
  final String? sessionId;

  int? get minutes => int.tryParse(minutesText.trim());

  /// Field key → message. Empty when the input can be saved.
  Map<String, String> validate() {
    final errors = <String, String>{};
    if (courseId == null || courseId!.trim().isEmpty) {
      errors['courseId'] = 'Choose a course.';
    }
    if (taskId == null || taskId!.trim().isEmpty) {
      errors['taskId'] = 'Choose the task you studied for.';
    }
    final text = minutesText.trim();
    final value = minutes;
    if (text.isEmpty) {
      errors['minutes'] = 'Enter how long you studied.';
    } else if (value == null || value < minMinutes || value > maxMinutes) {
      errors['minutes'] =
          'Enter whole minutes between $minMinutes and $maxMinutes.';
    }
    if (daysAgo < 0 || daysAgo > maxDaysAgo) {
      errors['daysAgo'] = 'Choose a day within the last week.';
    }
    return errors;
  }

  /// Builds the log. Call only when [validate] is empty. The study instant is
  /// [now] moved back by [daysAgo] whole days, so it is never in the future.
  StudyLog toStudyLog({required String id, required DateTime now}) {
    final errors = validate();
    if (errors.isNotEmpty) {
      throw StateError('Invalid manual log input: ${errors.values.join(' ')}');
    }
    final trimmedNotes = notes.trim();
    return StudyLog(
      id: id,
      taskId: taskId!,
      courseId: courseId!,
      sessionId: sessionId,
      studiedAt: now.subtract(Duration(days: daysAgo)),
      actualMinutes: minutes!,
      method: StudyLogMethod.manual,
      notes: trimmedNotes.isEmpty ? null : trimmedNotes,
      createdAt: now,
    );
  }
}
