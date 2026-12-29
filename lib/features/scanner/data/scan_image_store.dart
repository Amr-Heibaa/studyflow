import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../domain/scan_problem.dart';

/// Prepares scan images and deletes the temporary ones.
class ScanImageStore {
  ScanImageStore({
    Directory? cacheDirectory,
    this._scanPixels = 4096 * 3072,
    this._decodePixels = 8192 * 6144,
  }) : _cache = cacheDirectory ?? defaultCacheDirectory();

  final Directory _cache;

  final int _scanPixels;

  final int _decodePixels;

  /// The folder that holds the temporary images.
  @visibleForTesting
  static Directory defaultCacheDirectory() => Platform.isAndroid
      ? Directory('${Directory.systemTemp.parent.path}/cache')
      : Directory('${Directory.systemTemp.path}/studyflow_no_picker_cache');

  static const _uuid =
      '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
  static final _captureName = RegExp('^$_uuid\\d*\\.jpg\$');
  static final _copyFolderName = RegExp('^$_uuid\$');

  /// Checks the image and shrinks it if it is too large.
  Future<ScanProblem?> prepare(String path) async {
    try {
      if (!await File(path).exists()) return ScanProblem.imageMissing;
      final buffer = await ui.ImmutableBuffer.fromFilePath(path);
      try {
        final image = await ui.ImageDescriptor.encoded(buffer);
        try {
          final pixels = image.width * image.height;
          if (pixels <= _scanPixels) return null;
          if (!await _isJpeg(path)) {
            return pixels <= _decodePixels ? null : ScanProblem.imageTooLarge;
          }
          await _shrink(path, image, math.sqrt(_scanPixels / pixels));
          return null;
        } finally {
          image.dispose();
        }
      } finally {
        buffer.dispose();
      }
    } on Object {
      return ScanProblem.imageUnopenable;
    }
  }

  /// Checks if the image is a JPEG.
  static Future<bool> _isJpeg(String path) async {
    final start = await File(path).openRead(0, 2).expand((b) => b).toList();
    return start.length == 2 && start[0] == 0xFF && start[1] == 0xD8;
  }

  /// Makes the image smaller.
  Future<void> _shrink(
    String path,
    ui.ImageDescriptor original,
    double scale,
  ) async {
    final copy = await _owned(path);
    if (copy == null) throw const ScanFailure(ScanProblem.imageUnopenable);
    final codec = await original.instantiateCodec(
      targetWidth: math.max(1, (original.width * scale).floor()),
      targetHeight: math.max(1, (original.height * scale).floor()),
    );
    try {
      final image = (await codec.getNextFrame()).image;
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await copy.writeAsBytes(png!.buffer.asUint8List(), flush: true);
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  /// Checks that the file belongs to the app.
  Future<File?> _owned(String path) async {
    final cache = await _cache.resolveSymbolicLinks();
    final file = File(await File(path).resolveSymbolicLinks());
    return file.path.startsWith('$cache${Platform.pathSeparator}')
        ? file
        : null;
  }

  /// Deletes old images when the app starts.
  Future<void> cleanUpAbandoned(String? uid) async {
    if (uid != null && await _isRecoverableBy(uid)) return;
    await takeOwner();
    await sweepLeftovers();
  }

  static const _recoveryTime = Duration(hours: 1);

  /// Checks if this student can still get the image back.
  Future<bool> _isRecoverableBy(String uid) async {
    try {
      if (await _ownerFile.readAsString() != uid) return false;
      final opened = await _ownerFile.lastModified();
      return DateTime.now().difference(opened).abs() < _recoveryTime;
    } on FileSystemException {
      return false;
    }
  }

  /// The file that stores who opened the camera.
  File get _ownerFile => File('${_cache.path}/scanner_picker_owner');

  /// Saves who opened the camera or gallery.
  Future<void> rememberOwner(String uid) async {
    try {
      await _ownerFile.writeAsString(uid, flush: true);
    } on FileSystemException {
      // The owner stays unknown.
    }
  }

  /// Reads that student's ID, then deletes it.
  Future<String?> takeOwner() async {
    try {
      final uid = await _ownerFile.readAsString();
      await _ownerFile.delete();
      return uid;
    } on FileSystemException {
      return null;
    }
  }

  /// Deletes one temporary image.
  Future<void> discard(String path) async {
    try {
      final file = await _owned(path);
      if (file == null) return;
      await file.delete();
      if (file.parent.path != await _cache.resolveSymbolicLinks()) {
        await file.parent.delete();
      }
    } on FileSystemException {
      // The folder is gone or not empty.
    }
  }

  /// Deletes all leftover images.
  Future<void> sweepLeftovers({String? keep}) async {
    try {
      final kept = keep == null ? null : _nameInCache(keep);
      await for (final entry in _cache.list(followLinks: false)) {
        final name = _nameOf(entry.path);
        if (name == kept) continue;
        if (entry is File && _captureName.hasMatch(name)) {
          await discard(entry.path);
        } else if (entry is Directory && _copyFolderName.hasMatch(name)) {
          await for (final file in entry.list(followLinks: false)) {
            if (file is File) await discard(file.path);
          }
        }
      }
    } on FileSystemException {
      // The next cleanup tries again.
    }
  }

  /// Gets the name of the file or folder that holds the image.
  String _nameInCache(String path) {
    final file = File(path);
    final folder = _nameOf(file.parent.path);
    return _copyFolderName.hasMatch(folder) ? folder : _nameOf(path);
  }

  /// Gets the file name from a path.
  static String _nameOf(String path) => path.split(RegExp(r'[/\\]')).last;
}
