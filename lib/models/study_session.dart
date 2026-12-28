/// Shared models for planned study sessions (SF-005).
///
/// Mirrors `users/{uid}/studySessions/{sessionId}` in docs/DATABASE_DESIGN.md.
/// Pure Dart: no Flutter or Firebase imports. Firestore `Timestamp` mapping is
/// done by the repository (SF-024), never here.
library;

/// Lifecycle of a study session.
enum SessionStatus { planned, completed, missed, cancelled }

/// A study session that belongs to the accepted plan (or its history).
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

  /// A pinned session was fixed by the student; the engine keeps it if it is
  /// still valid and reports it otherwise.
  final bool isPinned;

  /// The `plannerState.planRevision` this session was accepted in.
  final int planRevision;
}
