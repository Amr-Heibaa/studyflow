import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/scan_problem.dart';

enum ScanImageOrigin { camera, gallery }

/// Where S19 gets its image from.
abstract interface class ScanImageSource {
  /// Path of the chosen image, or `null` when the student cancelled.
  /// Throws [ScanFailure].
  Future<String?> pick(ScanImageOrigin origin);

  /// The image (or [ScanFailure]) Android could not deliver because it
  /// destroyed the app while the camera or gallery was open; `null` if none.
  Future<String?> recoverLost();
}

/// System camera and gallery through `image_picker` (D-033).
///
/// On Android both write into the app cache: the camera saves its photo there
/// and a gallery choice is copied there, so the original is never handed to
/// the app. No size limit is passed: resizing would write a second copy, so
/// `ScanImageStore.prepare` shrinks very large photos instead.
class ImagePickerScanImageSource implements ScanImageSource {
  ImagePickerScanImageSource([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<String?> pick(ScanImageOrigin origin) async {
    try {
      final image = await _picker.pickImage(
        source: switch (origin) {
          ScanImageOrigin.camera => ImageSource.camera,
          ScanImageOrigin.gallery => ImageSource.gallery,
        },
      );
      return image?.path;
    } on PlatformException catch (error) {
      throw ScanFailure(_problemFor(error));
    } on Object {
      throw const ScanFailure(ScanProblem.selectionFailed);
    }
  }

  @override
  Future<String?> recoverLost() async {
    try {
      final lost = await _picker.retrieveLostData();
      final error = lost.exception;
      if (error != null) throw error;
      return lost.file?.path;
    } on PlatformException catch (error) {
      throw ScanFailure(_problemFor(error));
    } on Object {
      throw const ScanFailure(ScanProblem.selectionFailed);
    }
  }

  static ScanProblem _problemFor(PlatformException error) =>
      switch (error.code) {
        'camera_access_denied' => ScanProblem.cameraPermissionDenied,
        'no_available_camera' => ScanProblem.cameraUnavailable,
        'no_valid_image_uri' ||
        'missing_valid_image_uri' => ScanProblem.imageUnopenable,
        _ => ScanProblem.selectionFailed,
      };
}
