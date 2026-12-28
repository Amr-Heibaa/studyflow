/// Everything that can go wrong on S19, with the text the student sees.
///
/// Cancelling the camera, the gallery or a scan is not a problem and has no
/// entry here.
enum ScanProblem {
  cameraPermissionDenied(
    'Camera access is off',
    'Allow the camera for StudyFlow in your phone settings, or choose a '
        'photo from the gallery.',
  ),
  cameraUnavailable(
    'No camera available',
    'We could not open a camera on this phone. Choose a photo from the '
        'gallery instead.',
  ),
  selectionFailed(
    "We couldn't get that image",
    'Please try again, or choose another image.',
  ),
  imageUnopenable(
    "We couldn't open that image",
    'It may be damaged or in a format we do not support. Choose another one.',
  ),
  imageTooLarge(
    'That image is too large',
    'Choose a smaller image, or take a photo of the announcement instead.',
  ),
  imageMissing(
    'That image is no longer available',
    'Take the photo again or choose another image.',
  ),
  noText(
    "We couldn't read this image",
    'No readable English text was found. Retake it in good light, hold the '
        'camera flat, and make sure the whole announcement is in frame.',
  ),
  recognitionFailed(
    "The scan didn't finish",
    'Try again, or use another image.',
  );

  const ScanProblem(this.title, this.message);

  final String title;
  final String message;
}

/// Thrown by the scanner data layer. Carries no path, image or plugin text.
final class ScanFailure implements Exception {
  const ScanFailure(this.problem);

  final ScanProblem problem;

  @override
  String toString() => 'ScanFailure(${problem.name})';
}
