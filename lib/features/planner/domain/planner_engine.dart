/// The planner engine contract (SF-005).
///
/// Implemented in `domain/engine/` by SF-017 (free time), SF-018 (scoring and
/// deadline protection) and SF-019 (generator).
///
/// Rules for every implementation:
/// - pure and deterministic: same [PlanInput] ⇒ same [PlanResult];
/// - no `DateTime.now()`: time comes only from [PlanInput.now];
/// - no Flutter, Firebase or I/O.
library;

import 'plan_result.dart';
import 'planner_input.dart';

abstract interface class PlannerEngine {
  PlanResult generatePlan(PlanInput input);
}
