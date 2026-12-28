/// Shared planner bookkeeping model (SF-005).
///
/// Mirrors `users/{uid}/plannerState/current` in docs/DATABASE_DESIGN.md.
/// Pure Dart: no Flutter or Firebase imports.
library;

class PlannerState {
  const PlannerState({
    required this.planRevision,
    required this.inputRevision,
    required this.generatedFromInputRevision,
    this.horizonStart,
    this.horizonEnd,
    this.lastAcceptedAt,
  });

  /// State of a brand-new account: nothing planned yet.
  const PlannerState.initial()
    : planRevision = 0,
      inputRevision = 0,
      generatedFromInputRevision = 0,
      horizonStart = null,
      horizonEnd = null,
      lastAcceptedAt = null;

  /// Bumped every time the student accepts a plan.
  final int planRevision;

  /// Bumped by every mutation that affects planning (task, class, settings…).
  final int inputRevision;

  /// The [inputRevision] the accepted plan was generated from.
  final int generatedFromInputRevision;

  final DateTime? horizonStart;
  final DateTime? horizonEnd;
  final DateTime? lastAcceptedAt;
}
