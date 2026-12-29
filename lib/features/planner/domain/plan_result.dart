/// What the planner engine returns.
library;

import 'time_slot.dart';

/// A session suggested by the engine.
class ProposedSession {
  ProposedSession({
    required this.taskId,
    required this.courseId,
    required this.slot,
    this.isPinned = false,
  });

  final String taskId;
  final String courseId;

  /// When to study.
  final TimeSlot slot;

  /// The student chose this time.
  final bool isPinned;
}

/// Types of warnings.
enum PlanWarningType {
  /// Not enough free time before the deadline.
  shortage,

  /// The deadline passed.
  overdue,

  /// No minutes left, but the task is not completed.
  zeroRemaining,

  /// A pinned session is no longer valid.
  invalidPin,

  /// Work left for after this week.
  backlog,
}

/// A message for the student about the plan.
class PlanWarning {
  const PlanWarning({
    required this.type,
    required this.message,
    this.taskId,
    this.sessionId,
    this.missingMinutes,
  });

  final PlanWarningType type;

  /// The text the student reads.
  final String message;

  /// The task it is about.
  final String? taskId;

  /// The session it is about.
  final String? sessionId;

  /// Minutes that did not fit in the plan.
  final int? missingMinutes;
}

/// The suggested plan and its warnings.
class PlanResult {
  const PlanResult({
    this.sessions = const [],
    this.warnings = const [],
    this.explanations = const {},
  });

  /// The suggested sessions.
  final List<ProposedSession> sessions;

  /// Problems the student should know.
  final List<PlanWarning> warnings;

  /// The reason for each task.
  final Map<String, String> explanations;
}
