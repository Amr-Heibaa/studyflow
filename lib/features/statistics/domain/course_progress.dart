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

  /// Counts the progress from the tasks and study logs.
  factory CourseProgress.of(
    String courseId, {
    required Iterable<AcademicTask> tasks,
    required Iterable<StudyLog> logs,
  }) {
    // Tasks of this course that are not deleted.
    final eligible = tasks.where(
      (task) => task.courseId == courseId && !task.isDeleted,
    );
    return CourseProgress(
      completedTasks: eligible
          .where((task) => task.status == AcademicTaskStatus.completed)
          .length,
      totalTasks: eligible.length,
      // Add the minutes of this course's logs.
      studiedMinutes: logs
          .where((log) => log.courseId == courseId)
          .fold(0, (sum, log) => sum + log.actualMinutes),
    );
  }

  /// Finished tasks and all tasks.
  final int completedTasks;
  final int totalTasks;

  /// Minutes the student really studied.
  final int studiedMinutes;

  /// Null when the course has no tasks.
  double? get completion =>
      totalTasks == 0 ? null : completedTasks / totalTasks;
}
