import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/scanner/data/scan_image_source.dart';
import 'package:studyflow/features/scanner/domain/scan_problem.dart';
import 'package:studyflow/features/scanner/providers/scanner_providers.dart';

import 'fixtures/ocr_announcement_fixtures.dart';
import 'scanner_test_support.dart';

void main() {
  late FakeScanImageSource source;
  late FakeScanImageStore store;
  late FakeTextRecognitionService ocr;
  late ProviderContainer container;

  setUp(() {
    source = FakeScanImageSource();
    store = FakeScanImageStore();
    ocr = FakeTextRecognitionService();
    container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('student-1'),
        scanImageSourceProvider.overrideWithValue(source),
        scanImageStoreProvider.overrideWithValue(store),
        textRecognitionServiceProvider.overrideWithValue(ocr),
      ],
    );
    addTearDown(container.dispose);
  });

  ScannerState state() => container.read(scannerControllerProvider);
  ScannerController controller() =>
      container.read(scannerControllerProvider.notifier);

  Future<void> open() async {
    container.listen(scannerControllerProvider, (_, _) {});
    await pumpEventQueue();
  }

  Future<void> choose(String path) async {
    source.returns(path);
    await controller().pick(ScanImageOrigin.gallery);
  }

  group('opening', () {
    test('is busy until leftovers from an earlier run are swept', () async {
      container.listen(scannerControllerProvider, (_, _) {});
      expect(state().isBusy, isTrue);

      await pumpEventQueue();

      expect(state().isBusy, isFalse);
      expect(state().imagePath, isNull);
      expect(store.sweeps, [null]);
    });

    test('shows a photo Android returned after recreating the app', () async {
      store.owner = 'student-1';
      source.lost = () => '/cache/lost.jpg';

      await open();

      expect(state().imagePath, '/cache/lost.jpg');
      expect(store.sweeps, ['/cache/lost.jpg']);
      expect(store.discarded, isEmpty);
    });

    for (final owner in ['student-2', null]) {
      test('deletes a returned photo that belongs to $owner', () async {
        store.owner = owner;
        source.lost = () => '/cache/lost.jpg';

        await open();

        expect(state().imagePath, isNull);
        expect(state().isBusy, isFalse);
        expect(store.discarded, ['/cache/lost.jpg']);
        expect(store.sweeps, [null]);
      });
    }

    test("hides another student's returned error", () async {
      store.owner = 'student-2';
      source.lost = () => throw const ScanFailure(ScanProblem.selectionFailed);

      await open();

      expect(state().problem, isNull);
    });

    test('shows an error that Android returned the same way', () async {
      store.owner = 'student-1';
      source.lost = () => throw const ScanFailure(ScanProblem.selectionFailed);

      await open();

      expect(state().problem, ScanProblem.selectionFailed);
      expect(state().isBusy, isFalse);
    });
  });

  group('choosing an image', () {
    test('remembers who opened the picker only while it is open', () async {
      await open();
      final answer = Completer<String?>();
      source.answers.add(() => answer.future);
      final picking = controller().pick(ScanImageOrigin.camera);
      await pumpEventQueue();
      expect(store.owner, 'student-1');

      answer.complete(null);
      await picking;
      expect(store.owner, isNull);
    });

    test('a failure sweeps partial copies and keeps the image', () async {
      await open();
      await choose('/cache/a.jpg');
      store.sweeps.clear();
      source.fails(ScanProblem.selectionFailed);

      await controller().pick(ScanImageOrigin.gallery);

      expect(store.sweeps, ['/cache/a.jpg']);
      expect(state().imagePath, '/cache/a.jpg');
      expect(state().problem, ScanProblem.selectionFailed);
    });

    test('previews the chosen image', () async {
      await open();
      await choose('/cache/a.jpg');

      expect(source.origins, [ScanImageOrigin.gallery]);
      expect(state().imagePath, '/cache/a.jpg');
      expect(state().canScan, isTrue);
      expect(state().problem, isNull);
    });

    test('cancelling is not an error and sweeps the empty capture', () async {
      await open();
      source.returns(null);
      await controller().pick(ScanImageOrigin.camera);

      expect(state().problem, isNull);
      expect(state().imagePath, isNull);
      expect(state().isBusy, isFalse);
      expect(store.sweeps, [null, null]);
    });

    test('cancelling a replacement keeps the current image', () async {
      await open();
      await choose('/cache/a.jpg');
      source.returns(null);
      await controller().pick(ScanImageOrigin.camera);

      expect(state().imagePath, '/cache/a.jpg');
      expect(store.sweeps.last, '/cache/a.jpg');
      expect(store.discarded, isEmpty);
    });

    test('replacing an image deletes the previous copy', () async {
      await open();
      await choose('/cache/a.jpg');
      await choose('/cache/b.jpg');

      expect(state().imagePath, '/cache/b.jpg');
      expect(store.discarded, ['/cache/a.jpg']);
    });

    test(
      'a failed selection keeps the current image and can be retried',
      () async {
        await open();
        await choose('/cache/a.jpg');
        source.fails(ScanProblem.cameraPermissionDenied);
        await controller().pick(ScanImageOrigin.camera);

        expect(state().problem, ScanProblem.cameraPermissionDenied);
        expect(state().imagePath, '/cache/a.jpg');

        await choose('/cache/b.jpg');
        expect(state().problem, isNull);
        expect(state().imagePath, '/cache/b.jpg');
      },
    );

    test('a file that is not an image is refused and deleted', () async {
      store.problems['/cache/bad.jpg'] = ScanProblem.imageUnopenable;
      await open();
      await choose('/cache/bad.jpg');

      expect(state().problem, ScanProblem.imageUnopenable);
      expect(state().imagePath, isNull);
      expect(store.discarded, ['/cache/bad.jpg']);
    });

    test('a second tap while the picker is open does nothing', () async {
      await open();
      final picked = Completer<String?>();
      source.answers.add(() => picked.future);
      final first = controller().pick(ScanImageOrigin.camera);
      await controller().pick(ScanImageOrigin.gallery);

      expect(source.origins, [ScanImageOrigin.camera]);
      expect(state().isBusy, isTrue);

      picked.complete('/cache/a.jpg');
      await first;
      expect(state().imagePath, '/cache/a.jpg');
    });
  });

  group('scanning', () {
    test('returns the text and deletes the image', () async {
      final fixture = ocrAnnouncementFixtures.first;
      await open();
      await choose('/cache/a.jpg');
      ocr.returns('${fixture.text}\n');
      await controller().scan();

      expect(state().recognizedText, fixture.text);
      expect(state().imagePath, isNull);
      expect(state().canScan, isFalse);
      expect(store.discarded, ['/cache/a.jpg']);
    });

    for (final text in ['', ' \n\t ', '@@ ### ~~ |||']) {
      test('text ${text.codeUnits} counts as unreadable', () async {
        await open();
        await choose('/cache/a.jpg');
        ocr.returns(text);
        await controller().scan();

        expect(state().problem, ScanProblem.noText);
        expect(state().recognizedText, isNull);
        expect(state().imagePath, '/cache/a.jpg', reason: 'kept for a retry');
        expect(store.discarded, isEmpty);
      });
    }

    test('shows the text only after the image is deleted', () async {
      await open();
      await choose('/cache/a.jpg');
      ocr.returns('Quiz 3');
      store.deletion = Completer<void>();
      final scan = controller().scan();
      await pumpEventQueue();
      expect(store.discarded, ['/cache/a.jpg']);
      expect(state().phase, ScannerPhase.scanning);

      store.deletion!.complete();
      await scan;
      expect(state().recognizedText, 'Quiz 3');
    });

    test('recovers from an unreadable image with a new one', () async {
      await open();
      await choose('/cache/blurry.jpg');
      ocr
        ..returns('')
        ..returns('Quiz 3');
      await controller().scan();
      await choose('/cache/sharp.jpg');
      expect(state().problem, isNull);
      await controller().scan();

      expect(state().recognizedText, 'Quiz 3');
      expect(store.discarded, ['/cache/blurry.jpg', '/cache/sharp.jpg']);
    });

    test('a failed scan keeps the image and can be retried', () async {
      await open();
      await choose('/cache/a.jpg');
      ocr
        ..fails(ScanProblem.recognitionFailed)
        ..returns('Quiz 3');
      await controller().scan();
      expect(state().problem, ScanProblem.recognitionFailed);
      expect(state().canScan, isTrue);

      await controller().scan();
      expect(state().recognizedText, 'Quiz 3');
      expect(state().problem, isNull);
    });

    test('an image that disappeared is dropped', () async {
      await open();
      await choose('/cache/a.jpg');
      ocr.fails(ScanProblem.imageMissing);
      await controller().scan();

      expect(state().problem, ScanProblem.imageMissing);
      expect(state().imagePath, isNull);
    });

    test('does nothing without an image', () async {
      await open();
      await controller().scan();

      expect(ocr.recognized, isEmpty);
    });

    test('ignores scan and pick requests while scanning', () async {
      await open();
      await choose('/cache/a.jpg');
      final text = Completer<String>();
      ocr.answers.add(() => text.future);
      final first = controller().scan();
      await controller().scan();
      await controller().pick(ScanImageOrigin.camera);

      expect(ocr.recognized, hasLength(1));
      expect(source.origins, hasLength(1));

      text.complete('Quiz 3');
      await first;
      expect(state().recognizedText, 'Quiz 3');
    });

    test('a cancelled scan never shows its late result', () async {
      await open();
      await choose('/cache/a.jpg');
      final text = Completer<String>();
      ocr.answers.add(() => text.future);
      final scan = controller().scan();
      controller().cancelScan();
      expect(state().canScan, isTrue);

      text.complete('late');
      await scan;

      expect(state().recognizedText, isNull);
      expect(state().imagePath, '/cache/a.jpg');
      expect(store.discarded, isEmpty);
    });

    test('startOver clears the text for the next scan', () async {
      await open();
      await choose('/cache/a.jpg');
      ocr.returns('Quiz 3');
      await controller().scan();
      controller().startOver();

      expect(state().recognizedText, isNull);
      expect(state().isBusy, isFalse);
    });

    test('cancelling the next pick keeps the recognized text', () async {
      await open();
      await choose('/cache/a.jpg');
      ocr.returns('Quiz 3');
      await controller().scan();
      source.returns(null);
      await controller().pick(ScanImageOrigin.gallery);

      expect(state().recognizedText, 'Quiz 3');
    });
  });

  group('leaving the scanner', () {
    test('deletes the previewed image', () async {
      await open();
      await choose('/cache/a.jpg');
      container.dispose();
      await pumpEventQueue();

      expect(store.discarded, ['/cache/a.jpg']);
    });

    test('while scanning deletes the image and drops the result', () async {
      await open();
      await choose('/cache/a.jpg');
      final text = Completer<String>();
      ocr.answers.add(() => text.future);
      final scan = controller().scan();
      container.dispose();
      text.complete('late');
      await scan;

      expect(store.discarded, ['/cache/a.jpg']);
    });

    test('while the picker is open deletes the late image', () async {
      await open();
      final picked = Completer<String?>();
      source.answers.add(() => picked.future);
      final pick = controller().pick(ScanImageOrigin.camera);
      container.dispose();
      picked.complete('/cache/late.jpg');
      await pick;

      expect(store.discarded, ['/cache/late.jpg']);
    });

    test('closes the text recognizer', () async {
      final service = FakeTextRecognitionService();
      final scoped = ProviderContainer(
        overrides: [
          currentUidProvider.overrideWithValue('student-1'),
          scanImageSourceProvider.overrideWithValue(source),
          scanImageStoreProvider.overrideWithValue(store),
          textRecognitionServiceFactoryProvider.overrideWithValue(
            () => service,
          ),
        ],
      );
      addTearDown(scoped.dispose);
      final subscription = scoped.listen(scannerControllerProvider, (_, _) {});
      await pumpEventQueue();
      expect(service.closed, isFalse);

      subscription.close();
      await pumpEventQueue();

      expect(service.closed, isTrue);
    });
  });

  test('messages never expose technical details', () {
    for (final problem in ScanProblem.values) {
      expect(problem.title, isNotEmpty);
      expect(problem.message, isNotEmpty);
      expect(
        '${problem.title} ${problem.message}',
        isNot(
          matches(RegExp('exception|error|/|ML Kit', caseSensitive: false)),
        ),
      );
    }
  });
}
