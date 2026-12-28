import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/scanner/data/scan_image_store.dart';
import 'package:studyflow/features/scanner/domain/scan_problem.dart';

import 'scanner_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory sandbox;
  late Directory cache;
  late Directory gallery;
  late ScanImageStore store;

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('scan_store_');
    cache = await Directory('${sandbox.path}/cache').create();
    gallery = await Directory('${sandbox.path}/DCIM').create();
    store = ScanImageStore(cacheDirectory: cache);
  });
  tearDown(() => sandbox.delete(recursive: true));

  group('discard', () {
    test('deletes a captured photo in the app cache', () async {
      final photo = await writeFile('${cache.path}/${pickerUuid}123.jpg');

      await store.discard(photo.path);

      expect(photo.existsSync(), isFalse);
      expect(cache.existsSync(), isTrue);
    });

    test('deletes a gallery copy together with its picker folder', () async {
      final copy = await writeFile('${cache.path}/$pickerUuid/notice.jpg');

      await store.discard(copy.path);

      expect(copy.parent.existsSync(), isFalse);
      expect(cache.existsSync(), isTrue);
    });

    test('never deletes an image outside the app cache', () async {
      final original = await writeFile('${gallery.path}/notice.jpg');

      await store.discard(original.path);

      expect(original.readAsBytesSync(), tinyPng);
    });

    test('is not fooled by a path that climbs out of the cache', () async {
      final original = await writeFile('${gallery.path}/notice.jpg');

      await store.discard('${cache.path}/../DCIM/notice.jpg');

      expect(original.existsSync(), isTrue);
    });

    test(
      'is not fooled by a folder whose name starts like the cache',
      () async {
        final other = await writeFile('${sandbox.path}/cache_of_user/a.jpg');

        await store.discard(other.path);

        expect(other.existsSync(), isTrue);
      },
    );

    test('keeps other files that share the folder', () async {
      final copy = await writeFile('${cache.path}/$pickerUuid/a.jpg');
      final other = await writeFile('${cache.path}/$pickerUuid/b.jpg');

      await store.discard(copy.path);

      expect(copy.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
    });

    test('ignores a file that is already gone', () async {
      await store.discard('${cache.path}/${pickerUuid}9.jpg');
    });
  });

  group('sweepLeftovers', () {
    test('removes abandoned picker files and nothing else', () async {
      final cancelled = await writeFile(
        '${cache.path}/${pickerUuid}77.jpg',
        const [],
      );
      final orphan = await writeFile('${cache.path}/$pickerUuid/notice.png');
      final foreignFile = await writeFile('${cache.path}/other_plugin.jpg');
      final foreignFolder = await writeFile('${cache.path}/WebView/x.jpg');
      final original = await writeFile('${gallery.path}/$pickerUuid.jpg');

      await store.sweepLeftovers();

      expect(cancelled.existsSync(), isFalse);
      expect(orphan.parent.existsSync(), isFalse);
      expect(foreignFile.existsSync(), isTrue);
      expect(foreignFolder.existsSync(), isTrue);
      expect(original.existsSync(), isTrue);
    });

    test('keeps the image that is still in use', () async {
      final current = await writeFile('${cache.path}/$pickerUuid/notice.png');
      final cancelled = await writeFile('${cache.path}/${pickerUuid}77.jpg');

      await store.sweepLeftovers(keep: current.path);

      expect(current.existsSync(), isTrue);
      expect(cancelled.existsSync(), isFalse);
    });

    test('does nothing when the cache folder does not exist', () async {
      await ScanImageStore(cacheDirectory: Directory('${sandbox.path}/none'))
          .sweepLeftovers();
    });
  });

  group('prepare', () {
    test('accepts a real image', () async {
      final image = await writeFile('${cache.path}/a.png');

      expect(await store.prepare(image.path), isNull);
    });

    test('reports a missing file', () async {
      expect(
        await store.prepare('${cache.path}/gone.png'),
        ScanProblem.imageMissing,
      );
    });

    test('reports empty and non-image files as unopenable', () async {
      final empty = await writeFile('${cache.path}/empty.jpg', const []);
      final text = await writeFile('${cache.path}/fake.jpg', 'hello'.codeUnits);

      expect(await store.prepare(empty.path), ScanProblem.imageUnopenable);
      expect(await store.prepare(text.path), ScanProblem.imageUnopenable);
    });

    group('with a very large image', () {
      late ScanImageStore small;
      setUp(
        () => small = ScanImageStore(
          cacheDirectory: cache,
          scanPixels: 512,
          decodePixels: 1024,
        ),
      );

      test('shrinks the temporary JPEG and keeps its shape', () async {
        final photo = await writeFile('${cache.path}/a.jpg', smallJpeg);

        expect(await small.prepare(photo.path), isNull);

        expect(await _sizeOf(photo), (32, 16));
        expect(cache.listSync(), hasLength(1));
      });

      test('keeps a sideways photo upright', () async {
        final photo = await writeFile('${cache.path}/a.jpg', sidewaysJpeg);

        expect(await small.prepare(photo.path), isNull);

        expect(await _sizeOf(photo), (16, 32));
      });

      test('leaves an image within the limit untouched', () async {
        final photo = await writeFile('${cache.path}/a.jpg', smallJpeg);

        expect(await store.prepare(photo.path), isNull);

        expect(photo.readAsBytesSync(), smallJpeg);
      });

      test('never rewrites an image outside the app cache', () async {
        final original = await writeFile('${gallery.path}/a.jpg', smallJpeg);

        expect(await small.prepare(original.path), ScanProblem.imageUnopenable);

        expect(original.readAsBytesSync(), smallJpeg);
      });

      test(
        'changes nothing at exactly the limit, shrinks just above',
        () async {
          final at = await writeFile('${cache.path}/at.jpg', smallJpeg);
          final above = await writeFile('${cache.path}/above.jpg', smallJpeg);

          await ScanImageStore(
            cacheDirectory: cache,
            scanPixels: 64 * 32,
          ).prepare(at.path);
          await ScanImageStore(
            cacheDirectory: cache,
            scanPixels: 64 * 32 - 1,
          ).prepare(above.path);

          expect(at.readAsBytesSync(), smallJpeg);
          final (width, height) = await _sizeOf(above);
          expect(width * height, lessThan(64 * 32));
        },
      );

      test('a damaged large JPEG never throws or touches others', () async {
        final other = await writeFile('${cache.path}/b.jpg', smallJpeg);
        for (final length in [2, 20, smallJpeg.length ~/ 2]) {
          final cut = await writeFile(
            '${cache.path}/cut.jpg',
            smallJpeg.sublist(0, length),
          );
          expect(
            await small.prepare(cut.path),
            anyOf(isNull, ScanProblem.imageUnopenable),
          );
        }
        expect(other.readAsBytesSync(), smallJpeg);
      });

      test('refuses other formats that must be decoded in full', () async {
        final huge = await writeFile('${cache.path}/a.png', await _png(64, 32));
        final large = await writeFile(
          '${cache.path}/b.png',
          await _png(32, 32),
        );

        expect(await small.prepare(huge.path), ScanProblem.imageTooLarge);
        expect(await small.prepare(large.path), isNull);
      });
    });
  });

  group('cleanUpAbandoned at app start', () {
    late File copy;
    late File capture;
    late File marker;
    setUp(() async {
      copy = await writeFile('${cache.path}/$pickerUuid/notice.jpg');
      capture = await writeFile('${cache.path}/${pickerUuid}77.jpg');
      marker = File('${cache.path}/scanner_picker_owner');
    });

    test('deletes images of a killed app when no picker was open', () async {
      final unrelated = await writeFile('${cache.path}/other_plugin.jpg');
      final original = await writeFile('${gallery.path}/$pickerUuid.jpg');

      await store.cleanUpAbandoned('student-1');

      expect(cache.listSync().map((e) => e.path), [
        endsWith('other_plugin.jpg'),
      ]);
      expect(unrelated.readAsBytesSync(), tinyPng);
      expect(original.readAsBytesSync(), tinyPng);
    });

    test('keeps a photo its owner can still recover in S19', () async {
      await store.rememberOwner('student-1');

      await store.cleanUpAbandoned('student-1');

      expect(capture.existsSync(), isTrue);
      expect(await store.takeOwner(), 'student-1');
    });

    for (final uid in ['student-2', null]) {
      test('deletes the photo and its owner for account $uid', () async {
        await store.rememberOwner('student-1');

        await store.cleanUpAbandoned(uid);

        expect(cache.listSync(), isEmpty);
      });
    }

    test('deletes a photo its owner did not recover in time', () async {
      await store.rememberOwner('student-1');
      await marker.setLastModified(
        DateTime.now().subtract(const Duration(hours: 1, minutes: 1)),
      );

      await store.cleanUpAbandoned('student-1');

      expect(cache.listSync(), isEmpty);
    });

    test('one entry that cannot be deleted does not stop the rest', () async {
      // A folder where the picker would have a file.
      await writeFile('${copy.parent.path}/nested/keep.txt');

      await store.cleanUpAbandoned('student-1');

      expect(copy.existsSync(), isFalse);
      expect(capture.existsSync(), isFalse);
    });

    test('is safe when the cache folder does not exist', () async {
      await ScanImageStore(cacheDirectory: Directory('${sandbox.path}/none'))
          .cleanUpAbandoned('student-1');
    });

    test('has no default folder outside Android', () {
      // The Android path rule would point at a folder that is not ours.
      expect(
        ScanImageStore.defaultCacheDirectory().parent.path,
        Directory.systemTemp.path,
      );
    });
  });

  group('owner of an open picker', () {
    test('is remembered across app starts and taken once', () async {
      await store.rememberOwner('student-1');
      final restarted = ScanImageStore(cacheDirectory: cache);

      expect(await restarted.takeOwner(), 'student-1');
      expect(await restarted.takeOwner(), isNull);
      expect(cache.listSync(), isEmpty);
    });

    test('is unknown when it could not be stored', () async {
      final broken = ScanImageStore(
        cacheDirectory: Directory('${sandbox.path}/none'),
      );

      await broken.rememberOwner('student-1');

      expect(await broken.takeOwner(), isNull);
    });
  });
}

Future<(int, int)> _sizeOf(File file) async {
  final codec = await ui.instantiateImageCodec(await file.readAsBytes());
  final image = (await codec.getNextFrame()).image;
  return (image.width, image.height);
}

Future<List<int>> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}
