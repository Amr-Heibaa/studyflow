/// The planner repository contract (SF-005).
///
/// Only the interface lives here. The Firestore implementation, with the
/// atomic acceptance transaction and stale-proposal check, is SF-024 (M2).
/// Tests use a fake that implements this interface.
library;

import '../../../models/planner_state.dart';
import '../../../models/study_session.dart';
import 'plan_result.dart';
import 'time_slot.dart';

/// A generated plan waiting for the student's decision.
/// It remembers which revisions it was built from, so an outdated proposal
/// can be rejected instead of overwriting newer data.
class PlanProposal {
  const PlanProposal({
    required this.result,
    required this.basedOnInputRevision,
    required this.basedOnPlanRevision,
    required this.generatedAt,
  });

  final PlanResult result;
  final int basedOnInputRevision;
  final int basedOnPlanRevision;
  final DateTime generatedAt;
}

/// Thrown by [PlannerRepository.acceptPlan] when data changed after the
/// proposal was generated. The UI asks the student to regenerate.
class StaleProposalException implements Exception {
  const StaleProposalException(this.message);

  final String message;

  @override
  String toString() => 'StaleProposalException: $message';
}

/// Thrown by [PlannerRepository.moveSession] when the new time is not allowed.
class InvalidMoveException implements Exception {
  const InvalidMoveException(this.reason);

  /// Shown to the student, e.g. "Overlaps your Physics lecture".
  final String reason;

  @override
  String toString() => 'InvalidMoveException: $reason';
}

/// A manual unpin was refused because the session is no longer eligible.
class InvalidUnpinException implements Exception {
  const InvalidUnpinException(this.reason);

  final String reason;

  @override
  String toString() => 'InvalidUnpinException: $reason';
}

abstract interface class PlannerRepository {
  /// Sessions whose start is in `[from, to)`, updated live.
  Stream<List<StudySession>> watchSessions({
    required DateTime from,
    required DateTime to,
  });

  /// The current plannerState document, updated live.
  Stream<PlannerState> watchPlannerState();

  /// Atomically replaces the future planned sessions with [proposal].
  /// Keeps completed/missed/cancelled history and bumps `planRevision`.
  /// Throws [StaleProposalException] if revisions no longer match.
  Future<void> acceptPlan(PlanProposal proposal);

  /// Moves one session to [newSlot] after validation and pins it atomically.
  /// Throws [InvalidMoveException] with a reason when refused.
  Future<void> moveSession({
    required String sessionId,
    required TimeSlot newSlot,
  });

  /// Unpins an eligible future planned session without changing its time.
  /// Already-unpinned eligible sessions are a no-op; refusals write nothing.
  /// Throws [InvalidUnpinException] when the session is ineligible.
  Future<void> unpinSession({required String sessionId});
}
