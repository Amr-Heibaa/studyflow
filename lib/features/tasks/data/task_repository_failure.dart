/// Safe failures surfaced by the academic-task data layer.
enum TaskRepositoryError {
  signedOut,
  permissionDenied,
  notFound,
  alreadyExists,
  invalidData,
  inactiveCourse,
  deletedTask,
  accountSetupIncomplete,
  unavailable,
  unknown,
}

final class TaskRepositoryFailure implements Exception {
  const TaskRepositoryFailure(this.code);

  final TaskRepositoryError code;

  String get message => switch (code) {
    TaskRepositoryError.signedOut =>
      'Sign in again to continue managing tasks.',
    TaskRepositoryError.permissionDenied =>
      'You do not have permission to access these tasks.',
    TaskRepositoryError.notFound => 'This task no longer exists.',
    TaskRepositoryError.alreadyExists => 'This task already exists.',
    TaskRepositoryError.invalidData =>
      'The saved task data is invalid. Please contact support.',
    TaskRepositoryError.inactiveCourse =>
      'Choose an active course before saving this task.',
    TaskRepositoryError.deletedTask =>
      'A deleted task cannot be edited or completed.',
    TaskRepositoryError.accountSetupIncomplete =>
      'Your account setup is incomplete. Sign in again or contact support.',
    TaskRepositoryError.unavailable =>
      'Tasks are temporarily unavailable. Check your connection.',
    TaskRepositoryError.unknown => 'Could not save the task. Please try again.',
  };

  @override
  String toString() => 'TaskRepositoryFailure($code)';
}

// Turns a task failure into a message for the UI.
String taskErrorMessage(Object error) => error is TaskRepositoryFailure
    ? error.message
    : 'Could not complete the task action. Please try again.';
