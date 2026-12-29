import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/scan_problem.dart';

/// Where the image comes from.
enum ScanImageOrigin { camera, gallery }

/// Gets an image to scan.
abstract interface class ScanImageSource {
  /// Gets an image from the camera or gallery.
  Future<String?> pick(ScanImageOrigin origin);

  /// Gets back an image lost when Android closed the app.
  Future<String?> recoverLost();
}

/// Uses the phone's camera and gallery.
class ImagePickerScanImageSource implements ScanImageSource {
  ImagePickerScanImageSource([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Opens the camera or gallery.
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

  /// Gets back an image lost when Android closed the app.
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

  /// Turns a camera error into a scan problem.
  static ScanProblem _problemFor(PlatformException error) =>
      switch (error.code) {
        'camera_access_denied' => ScanProblem.cameraPermissionDenied,
        'no_available_camera' => ScanProblem.cameraUnavailable,
        'no_valid_image_uri' ||
        'missing_valid_image_uri' => ScanProblem.imageUnopenable,
        _ => ScanProblem.selectionFailed,
      };
}
