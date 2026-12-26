/// Compares the accepted plan with a proposal for S17 (SF-025).
///
/// Pure Dart: no Flutter, Firebase, I/O or `DateTime.now()`.
library;

import 'plan_result.dart';
import 'time_slot.dart';

/// What happens to one session if the proposal is accepted.
enum PlanChangeKind { added, moved, removed, kept }

/// An accepted session, in the same profile-local time as the proposal.
typedef AcceptedSlot = ({String taskId, TimeSlot slot});

class PlanChange {
  const PlanChange({
    required this.kind,
    required this.taskId,
    required this.slot,
    this.previousSlot,
  });

  final PlanChangeKind kind;
  final String taskId;

  /// The new time, or the freed time for [PlanChangeKind.removed].
  final TimeSlot slot;

  /// Set for [PlanChangeKind.moved]: the time in the accepted plan.
  final TimeSlot? previousSlot;
}

/// Sessions of one task at the same time are kept. What is left of each task
/// is paired in time order as moved; the rest is added or removed.
List<PlanChange> diffPlans(
  List<AcceptedSlot> accepted,
  List<ProposedSession> proposed,
) {
  final left = [...accepted]
    ..sort((a, b) => a.slot.start.compareTo(b.slot.start));
  final changes = <PlanChange>[];

  final unmatched = <ProposedSession>[];
  for (final p in proposed) {
    final same = left.indexWhere(
      (a) =>
          a.taskId == p.taskId &&
          a.slot.start == p.slot.start &&
          a.slot.end == p.slot.end,
    );
    if (same < 0) {
      unmatched.add(p);
      continue;
    }
    left.removeAt(same);
    changes.add(
      PlanChange(kind: PlanChangeKind.kept, taskId: p.taskId, slot: p.slot),
    );
  }

  for (final p in unmatched) {
    final old = left.indexWhere((a) => a.taskId == p.taskId);
    changes.add(
      PlanChange(
        kind: old < 0 ? PlanChangeKind.added : PlanChangeKind.moved,
        taskId: p.taskId,
        slot: p.slot,
        previousSlot: old < 0 ? null : left.removeAt(old).slot,
      ),
    );
  }

  for (final a in left) {
    changes.add(
      PlanChange(kind: PlanChangeKind.removed, taskId: a.taskId, slot: a.slot),
    );
  }
  return changes..sort((a, b) => a.slot.start.compareTo(b.slot.start));
}
