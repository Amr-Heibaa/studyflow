import '../../../models/academic_enums.dart';
import '../../../models/academic_task.dart';
import '../../../models/study_log.dart';

/// One course's progress, derived from its tasks and study logs and never
/// stored (SF-031, D-040).
///
/// Every task of the course that is not deleted is eligible, whatever its
/// status, type or deadline. An archived course is counted the same way.
final class CourseProgress {
  const CourseProgress({
    required this.completedTasks,
    required this.totalTasks,
    required this.studiedMinutes,
  });

  factory CourseProgress.of(
    String courseId, {
    required Iterable<AcademicTask> tasks,
    required Iterable<StudyLog> logs,
  }) {
    final eligible = tasks.where(
      (task) => task.courseId == courseId && !task.isDeleted,
    );
    return CourseProgress(
      completedTasks: eligible
          .where((task) => task.status == AcademicTaskStatus.completed)
          .length,
      totalTasks: eligible.length,
      studiedMinutes: logs
          .where((log) => log.courseId == courseId)
          .fold(0, (sum, log) => sum + log.actualMinutes),
    );
  }

  final int completedTasks;
  final int totalTasks;

  /// Actual study time, from logs only. Separate from [completion].
  final int studiedMinutes;

  /// Completed tasks over all tasks (0–1), or null without any task.
  double? get completion =>
      totalTasks == 0 ? null : completedTasks / totalTasks;
}
