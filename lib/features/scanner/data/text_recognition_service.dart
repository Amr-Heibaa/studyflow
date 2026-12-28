import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../domain/scan_problem.dart';

/// Reads the text in one image.
abstract interface class TextRecognitionService {
  /// The recognized text with its line breaks; empty when there is none.
  /// Throws [ScanFailure].
  Future<String> recognize(String imagePath);

  Future<void> close();
}

/// On-device ML Kit Latin recognizer (D-033, D-034). The image never leaves
/// the phone, and neither the image nor the text is logged.
class MlKitTextRecognitionService implements TextRecognitionService {
  MlKitTextRecognitionService([TextRecognizer? recognizer])
    : _recognizer = recognizer ?? latinRecognizer();

  static TextRecognizer latinRecognizer() =>
      TextRecognizer(script: TextRecognitionScript.latin);

  final TextRecognizer _recognizer;

  /// Completes when every request so far has finished. New requests and
  /// [close] wait for it, so ML Kit handles one image at a time and is never
  /// closed mid-request.
  Future<void> _idle = Future.value();
  Future<void>? _closing;

  @override
  Future<String> recognize(String imagePath) {
    if (_closing != null) {
      return Future.error(const ScanFailure(ScanProblem.recognitionFailed));
    }
    final result = _idle.then((_) => _recognize(imagePath));
    _idle = result.then((_) {}, onError: (_) {});
    return result;
  }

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
      // Not only PlatformException: the plugin's own result parsing can throw.
      throw const ScanFailure(ScanProblem.recognitionFailed);
    }
  }

  @override
  Future<void> close() =>
      _closing ??= _idle.then((_) => _recognizer.close()).catchError((_) {});
}
