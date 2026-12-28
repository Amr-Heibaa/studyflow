import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../domain/scan_problem.dart';

/// Prepares scan images and deletes the temporary copies the app owns.
///
/// Ownership rule: a file belongs to the app only when its real path is inside
/// the app's private cache directory. Anything else is the student's file and
/// is never changed or deleted.
class ScanImageStore {
  ScanImageStore({
    Directory? cacheDirectory,
    this._scanPixels = 4096 * 3072,
    this._decodePixels = 8192 * 6144,
  }) : _cache = cacheDirectory ?? defaultCacheDirectory();

  final Directory _cache;

  /// ML Kit loads the whole image into memory (4 bytes per pixel), and Android
  /// kills the app when a very large photo does not fit. Larger JPEGs are
  /// shrunk to this size, which keeps printed text readable.
  final int _scanPixels;

  /// Largest image in another format. Only JPEG can be decoded at a reduced
  /// size, so shrinking the others would need the same memory.
  final int _decodePixels;

  /// Flutter's temp directory on Android is `<app data>/code_cache`;
  /// `image_picker` writes to its sibling `<app data>/cache`. Elsewhere that
  /// sibling is not ours, so the default is a folder that is never created.
  @visibleForTesting
  static Directory defaultCacheDirectory() => Platform.isAndroid
      ? Directory('${Directory.systemTemp.parent.path}/cache')
      : Directory('${Directory.systemTemp.path}/studyflow_no_picker_cache');

  // Names image_picker_android gives its files: `<uuid><digits>.jpg` for a
  // capture (created before the camera opens, so it also remains after a
  // cancelled capture) and the folder `<uuid>/` for a gallery copy.
  static const _uuid =
      '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
  static final _captureName = RegExp('^$_uuid\\d*\\.jpg\$');
  static final _copyFolderName = RegExp('^$_uuid\$');

  /// `null` when [path] can be shown and scanned. A very large photo is first
  /// replaced by a smaller version of the temporary copy.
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

  static Future<bool> _isJpeg(String path) async {
    final start = await File(path).openRead(0, 2).expand((b) => b).toList();
    return start.length == 2 && start[0] == 0xFF && start[1] == 0xD8;
  }

  /// Overwrites the temporary copy, so there is still only one file to delete.
  /// The decoder applies the photo's EXIF rotation.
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

  /// [path] with links resolved, or `null` when it is not the app's own file.
  Future<File?> _owned(String path) async {
    final cache = await _cache.resolveSymbolicLinks();
    final file = File(await File(path).resolveSymbolicLinks());
    return file.path.startsWith('$cache${Platform.pathSeparator}')
        ? file
        : null;
  }

  /// Deletes images of an app that was killed. Runs at app start, when the
  /// signed-in account ([uid]) is known.
  ///
  /// A photo that Android is still returning to [uid] is kept, so S19 can
  /// recover it; it counts as abandoned after [_recoveryTime].
  Future<void> cleanUpAbandoned(String? uid) async {
    if (uid != null && await _isRecoverableBy(uid)) return;
    await takeOwner();
    await sweepLeftovers();
  }

  static const _recoveryTime = Duration(hours: 1);

  Future<bool> _isRecoverableBy(String uid) async {
    try {
      if (await _ownerFile.readAsString() != uid) return false;
      final opened = await _ownerFile.lastModified();
      return DateTime.now().difference(opened).abs() < _recoveryTime;
    } on FileSystemException {
      return false;
    }
  }

  File get _ownerFile => File('${_cache.path}/scanner_picker_owner');

  /// Remembers who is opening the camera or gallery, in case Android destroys
  /// the app before the picker returns.
  Future<void> rememberOwner(String uid) async {
    try {
      await _ownerFile.writeAsString(uid, flush: true);
    } on FileSystemException {
      // Unknown owner: a lost photo is deleted instead of shown.
    }
  }

  /// The UID from [rememberOwner], which is then forgotten; `null` if unknown.
  Future<String?> takeOwner() async {
    try {
      final uid = await _ownerFile.readAsString();
      await _ownerFile.delete();
      return uid;
    } on FileSystemException {
      return null;
    }
  }

  /// Deletes [path] if the app owns it. A file that cannot be deleted now is
  /// removed by the next [sweepLeftovers].
  Future<void> discard(String path) async {
    try {
      final file = await _owned(path);
      if (file == null) return;
      await file.delete();
      if (file.parent.path != await _cache.resolveSymbolicLinks()) {
        await file.parent.delete();
      }
    } on FileSystemException {
      // Already gone, or the folder still holds another file.
    }
  }

  /// Deletes picker files left by a cancelled capture or a killed app, except
  /// [keep].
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
      // The next sweep tries again.
    }
  }

  /// The entry directly under the cache that holds [path].
  String _nameInCache(String path) {
    final file = File(path);
    final folder = _nameOf(file.parent.path);
    return _copyFolderName.hasMatch(folder) ? folder : _nameOf(path);
  }

  static String _nameOf(String path) => path.split(RegExp(r'[/\\]')).last;
}
