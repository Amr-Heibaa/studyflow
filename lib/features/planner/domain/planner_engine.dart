/// The planner engine interface.
library;

import 'plan_result.dart';
import 'planner_input.dart';

/// Takes the student's data and returns a plan.
abstract interface class PlannerEngine {
  PlanResult generatePlan(PlanInput input);
}
