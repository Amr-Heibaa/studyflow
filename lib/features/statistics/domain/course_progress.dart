import '../../../models/academic_enums.dart';
import '../../../models/academic_task.dart';
import '../../../models/study_log.dart';

/// The progress of one course.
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

  final int studiedMinutes;

  /// Null when the course has no tasks.
  double? get completion =>
      totalTasks == 0 ? null : completedTasks / totalTasks;
}
