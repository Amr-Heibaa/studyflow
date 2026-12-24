// SFP-24 (SF-020): S19 with the real ML Kit recognizer and the real app cache.
//
// Only the system camera/gallery is replaced: the test writes synthetic images
// into the app cache with the names `image_picker` uses. No Firebase, no
// network. Run with an Android emulator or phone connected:
//   flutter test integration_test/scanner_ocr_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/scanner/data/scan_image_source.dart';
import 'package:studyflow/features/scanner/data/scan_image_store.dart';
import 'package:studyflow/features/scanner/data/text_recognition_service.dart';
import 'package:studyflow/features/scanner/domain/scan_problem.dart';
import 'package:studyflow/features/scanner/presentation/screens/academic_scanner_screen.dart';
import 'package:studyflow/features/scanner/providers/scanner_providers.dart';

import '../test/scanner/fixtures/ocr_announcement_fixtures.dart';

const _uuid = '3f2504e0-4f89-41d3-9a0c-0305e82c330';
final _cache = Directory('${Directory.systemTemp.parent.path}/cache');

final _gallery = find.byKey(const Key('scannerGalleryButton'));
final _scan = find.byKey(const Key('scannerScanButton'));
final _problem = find.byKey(const Key('scannerProblem'));
final _text = find.byKey(const Key('scannerRecognizedText'));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final announcement = ocrAnnouncementFixtures.first.text;

  testWidgets('S19 reads real images, recovers and cleans up', (tester) async {
    // Stands in for the student's own file: app data, but outside the cache.
    final original = File('${Directory.systemTemp.path}/sfp24_original.png');
    await original.writeAsBytes(await _renderPng(announcement));
    addTearDown(original.delete);
    final originalBytes = await original.readAsBytes();

    final abandoned = File('${_cache.path}/${_uuid}9123.jpg');
    await abandoned.writeAsBytes(const []);

    final blank = await _galleryCopy(1, await _renderPng(''));
    final readable = await _galleryCopy(2, originalBytes);
    final corrupt = await _galleryCopy(
      3,
      Uint8List.sublistView(originalBytes, 0, 60),
    );
    final images = [blank, readable, corrupt, original];
    // The picker creates a file when the student picks it, so the sweep that
    // runs on opening must not see these yet.
    final contents = [for (final image in images) await image.readAsBytes()];
    for (final image in [blank, readable, corrupt]) {
      await image.parent.delete(recursive: true);
    }
    var next = 0;
    Future<String?> pick() async {
      final index = next++;
      await images[index].parent.create(recursive: true);
      await images[index].writeAsBytes(contents[index]);
      return images[index].path;
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUidProvider.overrideWithValue('synthetic-student'),
          scanImageSourceProvider.overrideWithValue(_ScriptedSource(pick)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AcademicScannerScreen(),
        ),
      ),
    );
    await _waitFor(tester, () => _enabled(tester, _gallery));
    expect(abandoned.existsSync(), isFalse, reason: 'swept on opening');

    Future<void> chooseAndScan() async {
      await tester.ensureVisible(_gallery);
      await tester.tap(_gallery);
      await _waitFor(tester, () => _enabled(tester, _scan));
      await tester.ensureVisible(_scan);
      await tester.tap(_scan);
    }

    // Blank image: a clear message, and the image stays for a retry.
    await chooseAndScan();
    await _waitFor(
      tester,
      () => find.text(ScanProblem.noText.title).evaluate().isNotEmpty,
    );
    expect(blank.existsSync(), isTrue);

    // Recovery with a readable image.
    await chooseAndScan();
    await _waitFor(tester, () => _text.evaluate().isNotEmpty);
    final recognized = tester.widget<SelectableText>(_text).data!;
    debugPrint('SFP-24 synthetic OCR result: ${recognized.split('\n')}');
    expect(recognized, contains('Assignment 2'));
    expect(recognized, contains('15/12/2026'));
    expect(recognized, contains('Moodle'));
    expect(recognized.split('\n').length, greaterThanOrEqualTo(4));
    expect(blank.parent.existsSync(), isFalse, reason: 'replaced');
    expect(readable.parent.existsSync(), isFalse, reason: 'scanned');

    // A damaged file is refused or fails safely, and leaves nothing behind.
    await tester.ensureVisible(_gallery);
    await tester.tap(_gallery);
    await _waitFor(tester, () => _enabled(tester, _gallery) && (next == 3));
    if (corrupt.existsSync()) {
      await tester.ensureVisible(_scan);
      await tester.tap(_scan);
      await _waitFor(tester, () => _problem.evaluate().isNotEmpty);
    }
    expect(_problem, findsOneWidget);
    expect(_text, findsNothing);
    debugPrint(
      'SFP-24 damaged image: ${[for (final problem in ScanProblem.values)
        if (find.text(problem.title).evaluate().isNotEmpty) problem.name]}',
    );

    // A file outside the cache is scanned but never deleted.
    await chooseAndScan();
    await _waitFor(
      tester,
      () => find.textContaining('Assignment 2').evaluate().isNotEmpty,
    );
    expect(await original.readAsBytes(), originalBytes);
    expect(corrupt.parent.existsSync(), isFalse);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(_pickerFiles(), isEmpty);
  });

  testWidgets('one recognizer reads several images in a row', (tester) async {
    final service = MlKitTextRecognitionService();
    final store = ScanImageStore();
    for (final fixture in ocrAnnouncementFixtures.skip(1).take(3)) {
      final image = await _galleryCopy(4, await _renderPng(fixture.text));
      final text = await service.recognize(image.path);
      await store.discard(image.path);

      expect(_words(text), containsAll(_words(fixture.text).take(3)));
      expect(image.parent.existsSync(), isFalse);
    }
    await service.close();
  });

  testWidgets('a file ML Kit cannot decode fails safely', (tester) async {
    final service = MlKitTextRecognitionService();
    final broken = await _galleryCopy(5, Uint8List.fromList('no'.codeUnits));
    await expectLater(
      service.recognize(broken.path),
      throwsA(
        isA<ScanFailure>().having(
          (f) => f.problem,
          'problem',
          ScanProblem.recognitionFailed,
        ),
      ),
    );
    await service.close();
    await broken.parent.delete(recursive: true);
  });
}

class _ScriptedSource implements ScanImageSource {
  _ScriptedSource(this._pick);

  final Future<String?> Function() _pick;

  @override
  Future<String?> pick(ScanImageOrigin origin) => _pick();

  @override
  Future<String?> recoverLost() async => null;
}

Set<String> _words(String text) =>
    RegExp('[a-z0-9]+')
        .allMatches(text.toLowerCase())
        .map((match) => match[0]!)
        .toSet();

List<String> _pickerFiles() => [
  for (final entry in _cache.listSync())
    if (entry.path.contains(_uuid)) entry.path,
];

bool _enabled(WidgetTester tester, Finder button) =>
    button.evaluate().isNotEmpty &&
    tester.widget<ButtonStyleButton>(button).enabled;

Future<void> _waitFor(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 150; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (condition()) return;
  }
  fail('Timed out waiting for the scanner');
}

Future<File> _galleryCopy(int n, Uint8List bytes) async {
  final file = File('${_cache.path}/$_uuid$n/notice.png');
  await file.parent.create(recursive: true);
  return file.writeAsBytes(bytes);
}

Future<Uint8List> _renderPng(String text) async {
  const width = 1400.0;
  const height = 700.0;
  const bounds = ui.Rect.fromLTWH(0, 0, width, height);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, bounds)
    ..drawRect(bounds, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
  final paragraph =
      (ui.ParagraphBuilder(ui.ParagraphStyle(fontSize: 56, height: 1.6))
            ..pushStyle(ui.TextStyle(color: const ui.Color(0xFF000000)))
            ..addText(text))
          .build()
        ..layout(const ui.ParagraphConstraints(width: width - 80));
  canvas.drawParagraph(paragraph, const ui.Offset(40, 60));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width.toInt(), height.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}
