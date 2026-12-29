/// Models for study sessions.
library;

/// The status of a session.
enum SessionStatus { planned, completed, missed, cancelled }

/// A planned study session.
class StudySession {
  const StudySession({
    required this.id,
    required this.taskId,
    required this.courseId,
    required this.startAt,
    required this.endAt,
    required this.plannedMinutes,
    required this.status,
    required this.isPinned,
    required this.planRevision,
  });

  final String id;

  /// The task and course to study.
  final String taskId;
  final String courseId;

  /// When it starts and ends.
  final DateTime startAt;
  final DateTime endAt;
  final int plannedMinutes;
  final SessionStatus status;

  /// The student chose this time.
  final bool isPinned;

  /// The number of the plan that made it.
  final int planRevision;
}
