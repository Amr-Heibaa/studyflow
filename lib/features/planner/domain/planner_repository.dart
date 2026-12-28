/// The planner repository interface.
library;

import '../../../models/planner_state.dart';
import '../../../models/study_session.dart';
import 'plan_result.dart';
import 'time_slot.dart';

/// A plan waiting for the student to accept it.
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

/// Thrown when the plan is out of date.
class StaleProposalException implements Exception {
  const StaleProposalException(this.message);

  final String message;

  @override
  String toString() => 'StaleProposalException: $message';
}

/// Thrown when the new time is not allowed.
class InvalidMoveException implements Exception {
  const InvalidMoveException(this.reason);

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

/// Reads and changes the saved plan.
abstract interface class PlannerRepository {
  /// Sessions between [from] and [to].
  Stream<List<StudySession>> watchSessions({
    required DateTime from,
    required DateTime to,
  });

  Stream<PlannerState> watchPlannerState();

  /// Saves the plan the student accepted.
  Future<void> acceptPlan(PlanProposal proposal);

  /// Moves one session to [newSlot] after validation and pins it atomically.
  Future<void> moveSession({
    required String sessionId,
    required TimeSlot newSlot,
  });

  /// Unpins an eligible future planned session without changing its time.
  /// Already-unpinned eligible sessions are a no-op; refusals write nothing.
  /// Throws [InvalidUnpinException] when the session is ineligible.
  Future<void> unpinSession({required String sessionId});
}
