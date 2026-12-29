/// Safe failures surfaced by the course data layer.
enum CourseRepositoryError {
  signedOut,
  permissionDenied,
  notFound,
  alreadyExists,
  invalidData,
  accountSetupIncomplete,
  unavailable,
  unknown,
}

final class CourseRepositoryFailure implements Exception {
  const CourseRepositoryFailure(this.code);

  final CourseRepositoryError code;

  String get message => switch (code) {
    CourseRepositoryError.signedOut =>
      'Sign in again to continue managing courses.',
    CourseRepositoryError.permissionDenied =>
      'You do not have permission to access these courses.',
    CourseRepositoryError.notFound => 'This course no longer exists.',
    CourseRepositoryError.alreadyExists => 'This course already exists.',
    CourseRepositoryError.invalidData =>
      'The saved course data is invalid. Please contact support.',
    CourseRepositoryError.accountSetupIncomplete =>
      'Your account setup is incomplete. Sign in again or contact support.',
    CourseRepositoryError.unavailable =>
      'Courses are temporarily unavailable. Check your connection.',
    CourseRepositoryError.unknown =>
      'Could not save the course. Please try again.',
  };

  @override
  String toString() => 'CourseRepositoryFailure($code)';
}

// Turns a course failure into a message for the UI.
String courseErrorMessage(Object error) => error is CourseRepositoryFailure
    ? error.message
    : 'Could not complete the course action. Please try again.';
