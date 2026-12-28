/// Safe failures surfaced by the study-log data layer (SF-027).
enum StudyLogRepositoryError {
  signedOut,
  permissionDenied,
  taskNotFound,
  deletedTask,
  sessionNotFound,
  sessionNotPlanned,
  minutesOutOfRange,
  mismatchedLog,
  accountSetupIncomplete,
  invalidData,
  unavailable,
  unknown,
}

final class StudyLogRepositoryFailure implements Exception {
  const StudyLogRepositoryFailure(this.code);

  final StudyLogRepositoryError code;

  String get message => switch (code) {
    StudyLogRepositoryError.signedOut =>
      'Sign in again to log your study time.',
    StudyLogRepositoryError.permissionDenied =>
      'You do not have permission to log study time here.',
    StudyLogRepositoryError.taskNotFound =>
      'This task no longer exists, so the time was not logged.',
    StudyLogRepositoryError.deletedTask =>
      'This task was deleted, so the time was not logged.',
    StudyLogRepositoryError.sessionNotFound =>
      'This study session no longer exists, so the time was not logged.',
    StudyLogRepositoryError.sessionNotPlanned =>
      'This session is already completed or cancelled, so the time was not '
          'logged to it. Log it by hand without the session instead.',
    StudyLogRepositoryError.minutesOutOfRange =>
      'A manual log can record 1 to 600 minutes and a timer log 1 to 1440 '
          'minutes. Nothing was logged.',
    StudyLogRepositoryError.mismatchedLog =>
      'The task or course changed. Close this screen and try again.',
    StudyLogRepositoryError.accountSetupIncomplete =>
      'Your account setup is incomplete. Sign in again or contact support.',
    StudyLogRepositoryError.invalidData =>
      'The saved study data is invalid. Please contact support.',
    StudyLogRepositoryError.unavailable =>
      'Could not reach the server. Check your connection and try again.',
    StudyLogRepositoryError.unknown =>
      'Could not save your study time. Please try again.',
  };

  @override
  String toString() => 'StudyLogRepositoryFailure($code)';
}

String studyLogErrorMessage(Object? error) => error is StudyLogRepositoryFailure
    ? error.message
    : 'Could not save your study time. Please try again.';
