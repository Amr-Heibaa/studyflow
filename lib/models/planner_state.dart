/// The state of the student's plan.
library;

/// Counts the changes in the plan and in the student's data.
class PlannerState {
  const PlannerState({
    required this.planRevision,
    required this.inputRevision,
    required this.generatedFromInputRevision,
    this.horizonStart,
    this.horizonEnd,
    this.lastAcceptedAt,
  });

  /// A new account with no plan.
  const PlannerState.initial()
    : planRevision = 0,
      inputRevision = 0,
      generatedFromInputRevision = 0,
      horizonStart = null,
      horizonEnd = null,
      lastAcceptedAt = null;

  /// Increases when a plan is accepted.
  final int planRevision;

  /// Increases when the student's data changes.
  final int inputRevision;

  /// The data number the current plan was made from.
  final int generatedFromInputRevision;

  /// Start and end of the plan.
  final DateTime? horizonStart;
  final DateTime? horizonEnd;

  /// When the last plan was accepted.
  final DateTime? lastAcceptedAt;
}
