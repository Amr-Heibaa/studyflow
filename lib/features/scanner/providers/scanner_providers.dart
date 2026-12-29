import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import '../data/scan_image_source.dart';
import '../data/scan_image_store.dart';
import '../data/text_recognition_service.dart';
import '../domain/scan_problem.dart';

/// Gives access to the camera and gallery.
final scanImageSourceProvider = Provider<ScanImageSource>(
  (ref) => ImagePickerScanImageSource(),
);

/// Gives access to the temporary images.
final scanImageStoreProvider = Provider<ScanImageStore>(
  (ref) => ScanImageStore(),
);

/// Creates the text reader.
final textRecognitionServiceFactoryProvider =
    Provider<TextRecognitionService Function()>(
      (ref) => MlKitTextRecognitionService.new,
    );

/// The text reader of the open scanner.
final textRecognitionServiceProvider =
    Provider.autoDispose<TextRecognitionService>((ref) {
      final service = ref.watch(textRecognitionServiceFactoryProvider)();
      ref.onDispose(service.close);
      return service;
    });

/// Deletes old scan images when the app starts.
final scanImageCleanupProvider = FutureProvider<void>((ref) async {
  final (known, uid) = ref.watch(
    authStateProvider.select((auth) => (auth.hasValue, auth.value?.uid)),
  );
  if (known) await ref.watch(scanImageStoreProvider).cleanUpAbandoned(uid);
});

/// The steps of a scan.
enum ScannerPhase { preparing, idle, picking, scanning, recognized }

/// What the scanner screen shows now.
@immutable
class ScannerState {
  const ScannerState({
    required this.phase,
    this.imagePath,
    this.problem,
    this.recognizedText,
  });

  final ScannerPhase phase;

  final String? imagePath;

  final ScanProblem? problem;

  final String? recognizedText;

  /// True while the scanner is working.
  bool get isBusy =>
      phase == ScannerPhase.preparing ||
      phase == ScannerPhase.picking ||
      phase == ScannerPhase.scanning;

  /// True when an image is ready to scan.
  bool get canScan => !isBusy && imagePath != null;
}

/// Gives the scanner screen its controller.
final scannerControllerProvider =
    NotifierProvider.autoDispose<ScannerController, ScannerState>(
      ScannerController.new,
    );

/// Runs the scan from choosing an image to reading it.
class ScannerController extends Notifier<ScannerState> {
  late ScanImageSource _source;
  late ScanImageStore _store;
  late TextRecognitionService _recognizer;

  int _action = 0;
  String? _imagePath;
  String? _uid;

  @override
  ScannerState build() {
    _uid = ref.watch(currentUidProvider);
    _source = ref.watch(scanImageSourceProvider);
    _store = ref.watch(scanImageStoreProvider);
    _recognizer = ref.watch(textRecognitionServiceProvider);
    ref.onDispose(() {
      _action++;
      unawaited(_dropImage());
    });
    final action = ++_action;
    final uid = _uid;
    unawaited(Future.microtask(() => _prepare(action, uid)));
    return const ScannerState(phase: ScannerPhase.preparing);
  }

  /// Cleans up and gets back a lost image.
  Future<void> _prepare(int action, String? uid) async {
    const empty = ScannerState(phase: ScannerPhase.idle);
    String? recovered;
    ScanProblem? problem;
    try {
      recovered = await _source.recoverLost();
    } on ScanFailure catch (failure) {
      problem = failure.problem;
    }
    final owner = await _store.takeOwner();
    if (owner == null || owner != uid) {
      if (recovered != null) await _store.discard(recovered);
      recovered = null;
      problem = null;
    }
    await _store.sweepLeftovers(keep: recovered);
    if (recovered != null) return _accept(recovered, action, previous: empty);
    if (action != _action) return;
    state = _withProblem(empty, problem);
  }

  /// Opens the camera or gallery.
  Future<void> pick(ScanImageOrigin origin) async {
    if (state.isBusy) return;
    final previous = state;
    final action = ++_action;
    state = ScannerState(
      phase: ScannerPhase.picking,
      imagePath: _imagePath,
      recognizedText: previous.recognizedText,
    );
    final uid = _uid;
    if (uid != null) await _store.rememberOwner(uid);
    String? path;
    ScanProblem? problem;
    try {
      path = await _source.pick(origin);
    } on ScanFailure catch (failure) {
      problem = failure.problem;
    }
    await _store.takeOwner();
    if (path != null) return _accept(path, action, previous: previous);
    await _store.sweepLeftovers(keep: _imagePath);
    if (action != _action) return;
    state = problem == null ? previous : _withProblem(previous, problem);
  }

  /// Checks the new image and shows it.
  Future<void> _accept(
    String path,
    int action, {
    required ScannerState previous,
  }) async {
    final problem = await _store.prepare(path);
    if (action != _action || problem != null) {
      if (action == _action) state = _withProblem(previous, problem);
      return _store.discard(path);
    }
    final replaced = _imagePath;
    _imagePath = path;
    state = ScannerState(phase: ScannerPhase.idle, imagePath: path);
    if (replaced != null) await _store.discard(replaced);
  }

  /// Reads the text in the image.
  Future<void> scan() async {
    final path = _imagePath;
    if (path == null || state.isBusy) return;
    final action = ++_action;
    final ready = ScannerState(phase: ScannerPhase.idle, imagePath: path);
    state = ScannerState(phase: ScannerPhase.scanning, imagePath: path);
    try {
      final text = await _recognizer.recognize(path);
      if (action != _action) return;
      if (!_isReadable(text)) {
        state = _withProblem(ready, ScanProblem.noText);
        return;
      }
      await _dropImage();
      if (action != _action) return;
      state = ScannerState(
        phase: ScannerPhase.recognized,
        recognizedText: text.trim(),
      );
    } on ScanFailure catch (failure) {
      if (action != _action) return;
      if (failure.problem == ScanProblem.imageMissing) unawaited(_dropImage());
      state = ScannerState(
        phase: ScannerPhase.idle,
        imagePath: _imagePath,
        problem: failure.problem,
      );
    }
  }

  /// Cancels the scan and keeps the image.
  void cancelScan() {
    if (state.phase != ScannerPhase.scanning) return;
    _action++;
    state = ScannerState(phase: ScannerPhase.idle, imagePath: _imagePath);
  }

  /// Clears the last scan.
  void startOver() {
    if (state.phase != ScannerPhase.recognized) return;
    state = const ScannerState(phase: ScannerPhase.idle);
  }

  /// Deletes the current image.
  Future<void> _dropImage() async {
    final path = _imagePath;
    _imagePath = null;
    if (path != null) await _store.discard(path);
  }

  /// Adds an error to the state.
  static ScannerState _withProblem(ScannerState base, ScanProblem? problem) =>
      ScannerState(
        phase: base.phase,
        imagePath: base.imagePath,
        recognizedText: base.recognizedText,
        problem: problem,
      );

  /// Checks that the text has at least one word.
  static bool _isReadable(String text) => text.contains(RegExp('[A-Za-z]{2}'));
}
