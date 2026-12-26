/// Safe repository failure for use by downstream providers/UI. The original
/// Firebase error or student data is never included in the message.
final class PlannerRepositoryFailure implements Exception {
  const PlannerRepositoryFailure(this.message);

  final String message;

  @override
  String toString() => 'PlannerRepositoryFailure: $message';
}
