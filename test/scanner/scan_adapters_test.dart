import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:studyflow/features/scanner/data/scan_image_source.dart';
import 'package:studyflow/features/scanner/data/text_recognition_service.dart';
import 'package:studyflow/features/scanner/domain/scan_problem.dart';

import 'scanner_test_support.dart';

void main() {
  group('ImagePickerScanImageSource', () {
    late _FakePicker picker;
    late ImagePickerScanImageSource source;

    setUp(() {
      picker = _FakePicker();
      source = ImagePickerScanImageSource(picker);
    });

    test('opens the camera or the gallery and returns the path', () async {
      picker.result = () => XFile('/cache/a.jpg');

      expect(await source.pick(ScanImageOrigin.camera), '/cache/a.jpg');
      expect(await source.pick(ScanImageOrigin.gallery), '/cache/a.jpg');
      expect(picker.sources, [ImageSource.camera, ImageSource.gallery]);
    });

    test('cancelling returns null, not an error', () async {
      picker.result = () => null;

      expect(await source.pick(ScanImageOrigin.camera), isNull);
    });

    for (final (code, problem) in [
      ('camera_access_denied', ScanProblem.cameraPermissionDenied),
      ('no_available_camera', ScanProblem.cameraUnavailable),
      ('no_valid_image_uri', ScanProblem.imageUnopenable),
      ('missing_valid_image_uri', ScanProblem.imageUnopenable),
      ('already_active', ScanProblem.selectionFailed),
      ('anything_else', ScanProblem.selectionFailed),
    ]) {
      test('maps $code to $problem', () async {
        picker.result = () => throw PlatformException(code: code);

        await expectLater(
          source.pick(ScanImageOrigin.camera),
          throwsA(_failure(problem)),
        );
      });
    }

    test('maps an unexpected error to a safe failure', () async {
      picker
        ..result = (() => throw StateError('plugin bug'))
        ..lostError = StateError('plugin bug');

      await expectLater(
        source.pick(ScanImageOrigin.gallery),
        throwsA(_failure(ScanProblem.selectionFailed)),
      );
      await expectLater(
        source.recoverLost(),
        throwsA(_failure(ScanProblem.selectionFailed)),
      );
    });

    test('recovers an image lost to activity recreation', () async {
      picker.lost = LostDataResponse(
        file: XFile('/cache/lost.jpg'),
        type: RetrieveType.image,
      );

      expect(await source.recoverLost(), '/cache/lost.jpg');
    });

    test('recovers nothing when nothing was lost', () async {
      expect(await source.recoverLost(), isNull);
    });

    test('reports an error that happened while the app was gone', () async {
      picker.lost = LostDataResponse(
        exception: PlatformException(code: 'camera_access_denied'),
      );

      await expectLater(
        source.recoverLost(),
        throwsA(_failure(ScanProblem.cameraPermissionDenied)),
      );
    });
  });

  group('MlKitTextRecognitionService', () {
    late Directory folder;
    late String image;
    late _FakeRecognizer recognizer;
    late MlKitTextRecognitionService service;

    setUp(() async {
      folder = await Directory.systemTemp.createTemp('scan_ocr_');
      image = (await writeFile('${folder.path}/a.png')).path;
      recognizer = _FakeRecognizer();
      service = MlKitTextRecognitionService(recognizer);
    });
    tearDown(() => folder.delete(recursive: true));

    test('uses the Latin recognizer by default', () {
      expect(
        MlKitTextRecognitionService.latinRecognizer().script,
        TextRecognitionScript.latin,
      );
    });

    test('returns the text with its line breaks', () async {
      recognizer.results.add(() => 'Assignment 2\nDue 15 Dec 2026');

      expect(await service.recognize(image), 'Assignment 2\nDue 15 Dec 2026');
      expect(recognizer.paths, [image]);
    });

    test('maps an ML Kit error to a safe failure', () async {
      recognizer.results.add(
        () => throw PlatformException(code: 'TextRecognizerError'),
      );

      await expectLater(
        service.recognize(image),
        throwsA(_failure(ScanProblem.recognitionFailed)),
      );
    });

    test('maps an unexpected error to a safe failure', () async {
      recognizer.results.add(() => throw TypeError());

      await expectLater(
        service.recognize(image),
        throwsA(_failure(ScanProblem.recognitionFailed)),
      );
    });

    test('reports an image that disappeared, without calling ML Kit', () async {
      await expectLater(
        service.recognize('${folder.path}/gone.png'),
        throwsA(_failure(ScanProblem.imageMissing)),
      );
      expect(recognizer.paths, isEmpty);
    });

    test('never runs two recognitions at once', () async {
      final first = Completer<String>();
      recognizer.results
        ..add(() => first.future)
        ..add(() => 'second');

      final one = service.recognize(image);
      final two = service.recognize(image);
      await pumpEventQueue();
      expect(recognizer.paths, hasLength(1));

      first.complete('first');
      expect(await one, 'first');
      expect(await two, 'second');
    });

    test('works again after a failure', () async {
      recognizer.results
        ..add(() => throw PlatformException(code: 'x'))
        ..add(() => 'ok');

      await expectLater(service.recognize(image), throwsA(isA<ScanFailure>()));
      expect(await service.recognize(image), 'ok');
    });

    test('closes the recognizer once, after the running request', () async {
      final running = Completer<String>();
      recognizer.results.add(() => running.future);
      final result = service.recognize(image);
      final closing = service.close();
      await pumpEventQueue();
      expect(recognizer.closeCalls, 0);

      running.complete('done');
      expect(await result, 'done');
      await closing;
      await service.close();
      expect(recognizer.closeCalls, 1);
    });

    test('refuses work after it was closed', () async {
      await service.close();

      await expectLater(
        service.recognize(image),
        throwsA(_failure(ScanProblem.recognitionFailed)),
      );
      expect(recognizer.paths, isEmpty);
    });
  });
}

Matcher _failure(ScanProblem problem) =>
    isA<ScanFailure>().having((f) => f.problem, 'problem', problem);

class _FakePicker extends ImagePicker {
  XFile? Function() result = () => null;
  LostDataResponse lost = LostDataResponse.empty();
  Error? lostError;
  final sources = <ImageSource>[];

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    sources.add(source);
    return result();
  }

  @override
  Future<LostDataResponse> retrieveLostData() async {
    if (lostError case final error?) throw error;
    return lost;
  }
}

class _FakeRecognizer extends TextRecognizer {
  final results = <FutureOr<String> Function()>[];
  final paths = <String?>[];
  int closeCalls = 0;

  @override
  Future<RecognizedText> processImage(InputImage inputImage) async {
    paths.add(inputImage.filePath);
    return RecognizedText(text: await results.removeAt(0)(), blocks: const []);
  }

  @override
  Future<void> close() async => closeCalls++;
}
