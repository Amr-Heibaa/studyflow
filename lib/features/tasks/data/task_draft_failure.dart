/// The kinds of draft errors.
enum TaskDraftError { signedOut, notFound, storage }

/// The error thrown when a draft action fails.
final class TaskDraftFailure implements Exception {
  const TaskDraftFailure(this.code);

  final TaskDraftError code;

  /// The message to show the student.
  String get message => switch (code) {
    TaskDraftError.signedOut => 'Sign in again to continue with your drafts.',
    TaskDraftError.notFound => 'This draft no longer exists.',
    TaskDraftError.storage =>
      'Could not use the storage of this phone. Please try again.',
  };

  @override
  String toString() => 'TaskDraftFailure($code)';
}
