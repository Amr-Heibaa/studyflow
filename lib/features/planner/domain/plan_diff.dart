/// Compares the current plan with the new one.
library;

import 'plan_result.dart';
import 'time_slot.dart';

/// The type of change.
enum PlanChangeKind { added, moved, removed, kept }

/// A session in the current plan.
typedef AcceptedSlot = ({String taskId, TimeSlot slot});

/// One change between the two plans.
class PlanChange {
  const PlanChange({
    required this.kind,
    required this.taskId,
    required this.slot,
    this.previousSlot,
  });

  final PlanChangeKind kind;
  final String taskId;

  final TimeSlot slot;

  /// The old time if the session moved.
  final TimeSlot? previousSlot;
}

/// Returns the changes between the two plans.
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
