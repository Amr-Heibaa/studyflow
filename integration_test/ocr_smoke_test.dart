// SF-006 on-device OCR smoke test (spike).
//
// Draws a line of English text into a PNG in the app's temp folder, runs the
// ML Kit Latin text recognizer on it, then deletes the temp folder. Nothing is
// uploaded: ML Kit text recognition runs on the device.
//
// Run with an Android emulator or phone connected:
//   flutter test integration_test/ocr_smoke_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:integration_test/integration_test.dart';

const _smokeText = 'Assignment 2 due 15 Dec 2026';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ML Kit Latin recognizer reads English text on device', (
    tester,
  ) async {
    final result = await tester.runAsync(() async {
      final folder = await Directory.systemTemp.createTemp('studyflow_ocr_');
      final image = File('${folder.path}/smoke.png');
      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      try {
        await image.writeAsBytes(await _renderTextPng(_smokeText));
        final recognized = await recognizer.processImage(
          InputImage.fromFilePath(image.path),
        );
        return (text: recognized.text, folder: folder);
      } finally {
        await recognizer.close();
        if (folder.existsSync()) {
          await folder.delete(recursive: true);
        }
      }
    });

    final text = result!.text;
    debugPrint('SF-006 OCR smoke result: "$text"');

    final normalized = text.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    expect(normalized, contains('assignment'));
    expect(normalized, contains('dec'));
    expect(normalized, contains('2026'));
    expect(
      result.folder.existsSync(),
      isFalse,
      reason: 'the temp image must be deleted after recognition',
    );
  });
}

Future<Uint8List> _renderTextPng(String text) async {
  const width = 1400.0;
  const height = 300.0;
  const bounds = ui.Rect.fromLTWH(0, 0, width, height);

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, bounds)
    ..drawRect(bounds, ui.Paint()..color = const ui.Color(0xFFFFFFFF));

  final builder = ui.ParagraphBuilder(ui.ParagraphStyle(fontSize: 64))
    ..pushStyle(ui.TextStyle(color: const ui.Color(0xFF000000)))
    ..addText(text);
  final paragraph = builder.build()
    ..layout(const ui.ParagraphConstraints(width: width - 80));
  canvas.drawParagraph(paragraph, const ui.Offset(40, 110));

  final picture = recorder.endRecording();
  final rendered = await picture.toImage(width.toInt(), height.toInt());
  final bytes = await rendered.toByteData(format: ui.ImageByteFormat.png);
  rendered.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}
