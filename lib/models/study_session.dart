/// Models for study sessions.
library;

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
  final String taskId;
  final String courseId;
  final DateTime startAt;
  final DateTime endAt;
  final int plannedMinutes;
  final SessionStatus status;

  /// The student chose this time.
  final bool isPinned;

  final int planRevision;
}
