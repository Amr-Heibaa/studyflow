import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/auth_gate.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/scanner/data/scan_image_source.dart';
import 'package:studyflow/features/scanner/domain/scan_problem.dart';
import 'package:studyflow/features/scanner/presentation/screens/academic_scanner_screen.dart';
import 'package:studyflow/features/scanner/providers/scanner_providers.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';

import '../models/fake_repositories.dart';
import '../widgets/test_harness.dart';
import 'scanner_test_support.dart';

final _camera = find.byKey(const Key('scannerCameraButton'));
final _gallery = find.byKey(const Key('scannerGalleryButton'));
final _scan = find.byKey(const Key('scannerScanButton'));
final _cancel = find.byKey(const Key('scannerCancelButton'));
final _preview = find.byKey(const Key('scannerPreview'));
final _text = find.byKey(const Key('scannerRecognizedText'));

void main() {
  late Directory folder;
  late String imageA;
  late String imageB;
  late FakeScanImageSource source;
  late FakeScanImageStore store;
  late FakeTextRecognitionService ocr;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('scan_screen_');
    imageA = (await writeFile('${folder.path}/a.png')).path;
    imageB = (await writeFile('${folder.path}/b.png')).path;
    source = FakeScanImageSource();
    store = FakeScanImageStore();
    ocr = FakeTextRecognitionService();
  });
  tearDown(() => folder.delete(recursive: true));

  Future<void> openScanner(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
    ValueChanged<String>? onTextRecognized,
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUidProvider.overrideWithValue('student-1'),
          scanImageSourceProvider.overrideWithValue(source),
          scanImageStoreProvider.overrideWithValue(store),
          textRecognitionServiceFactoryProvider.overrideWithValue(() => ocr),
        ],
        child: MaterialApp(
          theme: brightness == Brightness.light
              ? AppTheme.light()
              : AppTheme.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AcademicScannerScreen(
                      onTextRecognized: onTextRecognized,
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder button) async {
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, Finder button) =>
      tester.widget<ButtonStyleButton>(button).enabled;

  testWidgets('starts without an image and explains the scan', (tester) async {
    await openScanner(tester);

    expect(find.text('Academic Scanner'), findsOneWidget);
    expect(find.text('No image selected'), findsOneWidget);
    expect(find.textContaining('English only'), findsOneWidget);
    expect(enabled(tester, _camera), isTrue);
    expect(enabled(tester, _gallery), isTrue);
    expect(enabled(tester, _scan), isFalse);
  });

  testWidgets('camera and gallery buttons use their own source', (
    tester,
  ) async {
    source
      ..returns(null)
      ..returns(null);
    await openScanner(tester);
    await tap(tester, _camera);
    await tap(tester, _gallery);

    expect(source.origins, [ScanImageOrigin.camera, ScanImageOrigin.gallery]);
  });

  testWidgets('previews the image and enables scanning', (tester) async {
    source.returns(imageA);
    await openScanner(tester);
    await tap(tester, _gallery);

    expect(_preview, findsOneWidget);
    expect(find.text('No image selected'), findsNothing);
    expect(enabled(tester, _scan), isTrue);
  });

  testWidgets('cancelling shows no error', (tester) async {
    source.returns(null);
    await openScanner(tester);
    await tap(tester, _camera);

    expect(find.text('No image selected'), findsOneWidget);
    for (final problem in ScanProblem.values) {
      expect(find.text(problem.title), findsNothing);
    }
  });

  testWidgets('blocks every action while the picker is open', (tester) async {
    final picked = Completer<String?>();
    source.answers.add(() => picked.future);
    await openScanner(tester);
    await tester.tap(_camera);
    await tester.pump();

    expect(enabled(tester, _camera), isFalse);
    expect(enabled(tester, _gallery), isFalse);
    expect(enabled(tester, _scan), isFalse);

    picked.complete(null);
    await tester.pumpAndSettle();
    expect(enabled(tester, _camera), isTrue);
  });

  testWidgets('shows progress while scanning, then the text', (tester) async {
    final text = Completer<String>();
    ocr.answers.add(() => text.future);
    source.returns(imageA);
    await openScanner(tester);
    await tap(tester, _gallery);
    await tester.ensureVisible(_scan);
    await tester.tap(_scan);
    await tester.pump();

    expect(find.text('Reading the text on your phone…'), findsOneWidget);
    expect(enabled(tester, _camera), isFalse);
    expect(enabled(tester, _gallery), isFalse);
    expect(enabled(tester, _scan), isFalse);

    text.complete('Assignment 2\nDue 15 Dec 2026');
    await tester.pumpAndSettle();

    expect(find.text('Text found'), findsOneWidget);
    expect(
      tester.widget<SelectableText>(_text).data,
      'Assignment 2\nDue 15 Dec 2026',
    );
    expect(_preview, findsNothing);
    expect(store.discarded, [imageA]);
  });

  testWidgets('a scan can be cancelled and its result is dropped', (
    tester,
  ) async {
    final text = Completer<String>();
    ocr.answers.add(() => text.future);
    source.returns(imageA);
    await openScanner(tester);
    await tap(tester, _gallery);
    await tester.ensureVisible(_scan);
    await tester.tap(_scan);
    await tester.pump();
    await tester.ensureVisible(_cancel);
    await tester.tap(_cancel);
    await tester.pumpAndSettle();
    text.complete('late');
    await tester.pumpAndSettle();

    expect(_preview, findsOneWidget);
    expect(_text, findsNothing);
    expect(enabled(tester, _scan), isTrue);
  });

  testWidgets('recovers from an unreadable image with another one', (
    tester,
  ) async {
    source
      ..returns(imageA)
      ..returns(imageB);
    ocr
      ..returns(' \n')
      ..returns('Quiz 3');
    await openScanner(tester);
    await tap(tester, _gallery);
    await tap(tester, _scan);

    expect(find.text(ScanProblem.noText.title), findsOneWidget);
    expect(_preview, findsOneWidget);

    await tap(tester, _camera);
    expect(find.text(ScanProblem.noText.title), findsNothing);
    expect(store.discarded, [imageA]);

    await tap(tester, _scan);
    expect(find.text('Quiz 3'), findsOneWidget);
  });

  testWidgets('retries a failed scan with the same image', (tester) async {
    source.returns(imageA);
    ocr
      ..fails(ScanProblem.recognitionFailed)
      ..returns('Quiz 3');
    await openScanner(tester);
    await tap(tester, _gallery);
    await tap(tester, _scan);

    expect(find.text(ScanProblem.recognitionFailed.title), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await tap(tester, _scan);
    expect(ocr.recognized, [imageA, imageA]);
    expect(find.text('Quiz 3'), findsOneWidget);
  });

  for (final problem in [
    ScanProblem.cameraPermissionDenied,
    ScanProblem.cameraUnavailable,
    ScanProblem.selectionFailed,
  ]) {
    testWidgets('explains ${problem.name} and stays usable', (tester) async {
      source.fails(problem);
      await openScanner(tester);
      await tap(tester, _camera);

      expect(find.text(problem.title), findsOneWidget);
      expect(find.text(problem.message), findsOneWidget);
      expect(enabled(tester, _camera), isTrue);
      expect(enabled(tester, _gallery), isTrue);
    });
  }

  testWidgets('hands the text over once and starts clean', (tester) async {
    final received = <String>[];
    source.returns(imageA);
    ocr.returns('Quiz 3');
    await openScanner(tester, onTextRecognized: received.add);
    await tap(tester, _gallery);
    await tap(tester, _scan);

    expect(received, ['Quiz 3']);
    expect(_text, findsNothing);
    expect(find.text('No image selected'), findsOneWidget);
  });

  testWidgets('going back deletes the image and closes the recognizer', (
    tester,
  ) async {
    final text = Completer<String>();
    ocr.answers.add(() => text.future);
    source.returns(imageA);
    await openScanner(tester);
    await tap(tester, _gallery);
    await tester.ensureVisible(_scan);
    await tester.tap(_scan);
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    text.complete('late');
    await tester.pumpAndSettle();

    expect(find.text('open'), findsOneWidget);
    expect(store.discarded, [imageA]);
    expect(ocr.closed, isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('fits a small screen with large text (${brightness.name})', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final text = Completer<String>();
      ocr
        ..returns('')
        ..answers.add(() => text.future);
      source.returns(imageA);

      await openScanner(tester, brightness: brightness, textScale: 2);
      expect(tester.takeException(), isNull);
      await tap(tester, _gallery);
      await tap(tester, _scan);
      expect(find.text(ScanProblem.noText.title), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(_scan);
      await tester.tap(_scan);
      await tester.pump();
      expect(tester.takeException(), isNull);
      text.complete('Assignment 2 ' * 30);
      await tester.pumpAndSettle();
      expect(find.text('Text found'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(Theme.of(tester.element(_text)).brightness, brightness);
    });
  }

  testWidgets('meets tap target and label guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    source.returns(imageA);
    await openScanner(tester);
    await tap(tester, _gallery);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
    // The contrast check runs in real time and starts loading the preview
    // file. Alternate real and fake time until the load is finished, so
    // Windows can delete the folder.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  });

  testWidgets('announces the result separately from the text', (tester) async {
    final semantics = tester.ensureSemantics();
    source.returns(imageA);
    ocr.returns('Quiz 3');
    await openScanner(tester);
    await tap(tester, _gallery);
    await tap(tester, _scan);

    expect(
      tester.getSemantics(find.text('Text found')),
      isSemantics(label: 'Text found', isLiveRegion: true),
    );
    semantics.dispose();
  });

  testWidgets('Tasks opens the scanner through its Scan task entry', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 12, 24);
    final tasks = FakeTaskRepository(now: () => now);
    final courses = FakeCourseRepository(now: () => now);
    await pumpStudyFlowApp(
      tester,
      overrides: [
        authStatusProvider.overrideWithValue(AuthStatus.signedIn),
        currentUidProvider.overrideWithValue('student-1'),
        taskRepositoryProvider.overrideWithValue(tasks),
        courseRepositoryProvider.overrideWithValue(courses),
        scanImageSourceProvider.overrideWithValue(source),
        scanImageStoreProvider.overrideWithValue(store),
        textRecognitionServiceFactoryProvider.overrideWithValue(() => ocr),
      ],
    );
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Tasks'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scannerUnavailableMessage')), findsNothing);

    await tester.tap(find.byKey(const Key('scanTaskButton')));
    await tester.pumpAndSettle();

    expect(find.byType(AcademicScannerScreen), findsOneWidget);
  });
}
