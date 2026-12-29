/// Exposes a safe planner error without raw Firebase details.
final class PlannerRepositoryFailure implements Exception {
  const PlannerRepositoryFailure(this.message);

  final String message;

  @override
  String toString() => 'PlannerRepositoryFailure: $message';
}
