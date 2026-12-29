import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../domain/scan_problem.dart';

/// Reads the text in an image.
abstract interface class TextRecognitionService {
  /// Returns the text in the image.
  Future<String> recognize(String imagePath);

  /// Closes the text reader.
  Future<void> close();
}

/// Reads text on the phone with ML Kit.
class MlKitTextRecognitionService implements TextRecognitionService {
  MlKitTextRecognitionService([TextRecognizer? recognizer])
    : _recognizer = recognizer ?? latinRecognizer();

  /// Creates a reader for English letters.
  static TextRecognizer latinRecognizer() =>
      TextRecognizer(script: TextRecognitionScript.latin);

  final TextRecognizer _recognizer;

  Future<void> _idle = Future.value();
  Future<void>? _closing;

  /// Reads images one at a time.
  @override
  Future<String> recognize(String imagePath) {
    if (_closing != null) {
      return Future.error(const ScanFailure(ScanProblem.recognitionFailed));
    }
    final result = _idle.then((_) => _recognize(imagePath));
    _idle = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Sends the image to ML Kit.
  Future<String> _recognize(String imagePath) async {
    if (!await File(imagePath).exists()) {
      throw const ScanFailure(ScanProblem.imageMissing);
    }
    try {
      final result = await _recognizer.processImage(
        InputImage.fromFilePath(imagePath),
      );
      return result.text;
    } on Object {
      throw const ScanFailure(ScanProblem.recognitionFailed);
    }
  }

  /// Closes ML Kit when it is done.
  @override
  Future<void> close() =>
      _closing ??= _idle.then((_) => _recognizer.close()).catchError((_) {});
}
