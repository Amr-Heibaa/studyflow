import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:studyflow/features/scanner/data/scan_image_source.dart';
import 'package:studyflow/features/scanner/data/scan_image_store.dart';
import 'package:studyflow/features/scanner/data/text_recognition_service.dart';
import 'package:studyflow/features/scanner/domain/scan_problem.dart';

/// Smallest valid PNG (1x1), so no image file has to be committed.
final tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY'
  '42YAAAAASUVORK5CYII=',
);

/// 64x32 white JPEG.
final smallJpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDACgcHiMeGSgjISMtKygwPGRBPDc3PHtYXUlkkYCZlo'
  '+AjIqgtObDoKrarYqMyP/L2u71////m8H////6/+b9//j/wAALCAAgAEABAREA/8QAFQABAQAA'
  'AAAAAAAAAAAAAAAAAAX/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/9oACAEBAAA/ALIAAAAAAAAAA/'
  '/Z',
);

/// The same picture stored sideways: its EXIF tag asks for a quarter turn, so
/// it is shown as 32x64.
final sidewaysJpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/4QAiRXhpZgAATU0AKgAAAAgAAQESAAMAAAABAAYAAAAAAA'
  'D/2wBDACgcHiMeGSgjISMtKygwPGRBPDc3PHtYXUlkkYCZlo+AjIqgtObDoKrarYqMyP/L2u71'
  '////m8H////6/+b9//j/wAALCAAgAEABAREA/8QAFQABAQAAAAAAAAAAAAAAAAAAAAX/xAAUEA'
  'EAAAAAAAAAAAAAAAAAAAAA/9oACAEBAAA/ALIAAAAAAAAAA//Z',
);

const pickerUuid = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';

/// Scripted picker: each call takes the next queued answer.
class FakeScanImageSource implements ScanImageSource {
  final answers = <FutureOr<String?> Function()>[];
  final origins = <ScanImageOrigin>[];
  FutureOr<String?> Function() lost = () => null;

  void returns(String? path) => answers.add(() => path);
  void fails(ScanProblem problem) =>
      answers.add(() => throw ScanFailure(problem));

  @override
  Future<String?> pick(ScanImageOrigin origin) async {
    origins.add(origin);
    return answers.removeAt(0)();
  }

  @override
  Future<String?> recoverLost() async => lost();
}

/// Records what the controller asked to delete, without touching the disk.
class FakeScanImageStore implements ScanImageStore {
  final discarded = <String>[];
  final sweeps = <String?>[];

  /// Keeps deletions pending while set.
  Completer<void>? deletion;
  final problems = <String, ScanProblem>{};

  /// Who opened the picker last, as remembered on disk.
  String? owner;

  @override
  Future<ScanProblem?> prepare(String path) async => problems[path];

  /// Accounts the app-start cleanup ran for.
  final cleanups = <String?>[];

  @override
  Future<void> cleanUpAbandoned(String? uid) async => cleanups.add(uid);

  @override
  Future<void> rememberOwner(String uid) async => owner = uid;

  @override
  Future<String?> takeOwner() async {
    final uid = owner;
    owner = null;
    return uid;
  }

  @override
  Future<void> discard(String path) async {
    discarded.add(path);
    await deletion?.future;
  }

  @override
  Future<void> sweepLeftovers({String? keep}) async => sweeps.add(keep);
}

class FakeTextRecognitionService implements TextRecognitionService {
  final answers = <FutureOr<String> Function()>[];
  final recognized = <String>[];
  bool closed = false;

  void returns(String text) => answers.add(() => text);
  void fails(ScanProblem problem) =>
      answers.add(() => throw ScanFailure(problem));

  @override
  Future<String> recognize(String path) async {
    recognized.add(path);
    return answers.removeAt(0)();
  }

  @override
  Future<void> close() async => closed = true;
}

Future<File> writeFile(String path, [List<int>? bytes]) async {
  final file = File(path);
  await file.parent.create(recursive: true);
  return file.writeAsBytes(bytes ?? tinyPng);
}
