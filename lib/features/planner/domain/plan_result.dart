/// What the planner engine returns (SF-005).
///
/// The result is only a *proposal*: nothing is saved until the student
/// accepts it through the PlannerRepository.
///
/// Pure Dart: no Flutter, Firebase or I/O.
library;

import 'time_slot.dart';

/// One study session the engine proposes.
class ProposedSession {
  ProposedSession({
    required this.taskId,
    required this.courseId,
    required this.slot,
    this.isPinned = false,
  });

  final String taskId;
  final String courseId;
  final TimeSlot slot;

  /// True if this is a kept pinned session rather than a new one.
  final bool isPinned;
}

/// Kinds of warnings from docs/SCHEDULING_ENGINE.md.
enum PlanWarningType {
  /// Not enough free time before a deadline inside the horizon.
  shortage,

  /// Deadline already passed; the task is not scheduled.
  overdue,

  /// Remaining minutes is 0 but the task is not completed.
  zeroRemaining,

  /// A pinned session is no longer valid (clash, past, after deadline…).
  invalidPin,

  /// Work left for a deadline after the 7-day horizon. A note, not a miss.
  backlog,
}

class PlanWarning {
  const PlanWarning({
    required this.type,
    required this.message,
    this.taskId,
    this.sessionId,
    this.missingMinutes,
  });

  final PlanWarningType type;

  /// Human-readable, actionable text for the student.
  final String message;

  final String? taskId;

  /// Set for [PlanWarningType.invalidPin].
  final String? sessionId;

  /// Set for [PlanWarningType.shortage] / [PlanWarningType.backlog].
  final int? missingMinutes;
}

class PlanResult {
  const PlanResult({
    this.sessions = const [],
    this.warnings = const [],
    this.explanations = const {},
  });

  /// Sessions in time order.
  final List<ProposedSession> sessions;
  final List<PlanWarning> warnings;

  /// taskId → why it was scheduled this way.
  final Map<String, String> explanations;
}
