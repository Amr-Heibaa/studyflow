/// Safe failures surfaced by the task-draft data layer.
enum TaskDraftError { signedOut, notFound, storage }

final class TaskDraftFailure implements Exception {
  const TaskDraftFailure(this.code);

  final TaskDraftError code;

  String get message => switch (code) {
    TaskDraftError.signedOut => 'Sign in again to continue with your drafts.',
    TaskDraftError.notFound => 'This draft no longer exists.',
    TaskDraftError.storage =>
      'Could not use the storage of this phone. Please try again.',
  };

  @override
  String toString() => 'TaskDraftFailure($code)';
}
