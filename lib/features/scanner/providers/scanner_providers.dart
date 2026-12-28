import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import '../data/scan_image_source.dart';
import '../data/scan_image_store.dart';
import '../data/text_recognition_service.dart';
import '../domain/scan_problem.dart';

final scanImageSourceProvider = Provider<ScanImageSource>(
  (ref) => ImagePickerScanImageSource(),
);

final scanImageStoreProvider = Provider<ScanImageStore>(
  (ref) => ScanImageStore(),
);

final textRecognitionServiceFactoryProvider =
    Provider<TextRecognitionService Function()>(
      (ref) => MlKitTextRecognitionService.new,
    );

/// One recognizer per open scanner; closed when the scanner closes.
final textRecognitionServiceProvider =
    Provider.autoDispose<TextRecognitionService>((ref) {
      final service = ref.watch(textRecognitionServiceFactoryProvider)();
      ref.onDispose(service.close);
      return service;
    });

/// Deletes scan images left by a killed app. `AuthGate` watches it, so it runs
/// at app start and when the account changes, never before the account is known.
final scanImageCleanupProvider = FutureProvider<void>((ref) async {
  final (known, uid) = ref.watch(
    authStateProvider.select((auth) => (auth.hasValue, auth.value?.uid)),
  );
  if (known) await ref.watch(scanImageStoreProvider).cleanUpAbandoned(uid);
});

enum ScannerPhase {
  /// Recovering a lost image and deleting leftovers.
  preparing,

  /// Waiting for the student, with or without an image.
  idle,

  /// The system camera or gallery is open.
  picking,

  /// ML Kit is reading the image.
  scanning,

  /// Text was found; the image is already deleted.
  recognized,
}

@immutable
class ScannerState {
  const ScannerState({
    required this.phase,
    this.imagePath,
    this.problem,
    this.recognizedText,
  });

  final ScannerPhase phase;

  /// Temporary image to preview; `null` when there is none.
  final String? imagePath;

  /// Shown until the next action.
  final ScanProblem? problem;

  /// Set only in [ScannerPhase.recognized].
  final String? recognizedText;

  bool get isBusy =>
      phase == ScannerPhase.preparing ||
      phase == ScannerPhase.picking ||
      phase == ScannerPhase.scanning;

  bool get canScan => !isBusy && imagePath != null;
}

final scannerControllerProvider =
    NotifierProvider.autoDispose<ScannerController, ScannerState>(
      ScannerController.new,
    );

/// S19: one image at a time, from choosing it to its recognized text.
///
/// The controller owns the temporary image: it deletes the image after a
/// successful scan, on replacement and when the scanner closes. Results that
/// arrive after the student moved on are dropped and their files deleted.
class ScannerController extends Notifier<ScannerState> {
  late ScanImageSource _source;
  late ScanImageStore _store;
  late TextRecognitionService _recognizer;

  /// Identifies the latest action; older ones must not touch the state.
  int _action = 0;
  String? _imagePath;
  String? _uid;

  @override
  ScannerState build() {
    // User-scoped (SF-009): another account never sees this student's scan.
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

  Future<void> _prepare(int action, String? uid) async {
    const empty = ScannerState(phase: ScannerPhase.idle);
    String? recovered;
    ScanProblem? problem;
    try {
      recovered = await _source.recoverLost();
    } on ScanFailure catch (failure) {
      problem = failure.problem;
    }
    // Another account may have signed in since the picker was opened.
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

  /// Opens the camera or gallery. Cancelling leaves everything as it was.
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
    // A cancelled capture leaves an empty file, a failed choice a partial copy.
    await _store.sweepLeftovers(keep: _imagePath);
    if (action != _action) return;
    state = problem == null ? previous : _withProblem(previous, problem);
  }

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

  /// Reads the text in the current image.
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
      // S19 tells the student the image is gone, so delete it first.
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

  /// Stops waiting for the running scan and keeps the image.
  void cancelScan() {
    if (state.phase != ScannerPhase.scanning) return;
    _action++;
    state = ScannerState(phase: ScannerPhase.idle, imagePath: _imagePath);
  }

  /// Clears a finished scan, e.g. after its text was handed to S20.
  void startOver() {
    if (state.phase != ScannerPhase.recognized) return;
    state = const ScannerState(phase: ScannerPhase.idle);
  }

  Future<void> _dropImage() async {
    final path = _imagePath;
    _imagePath = null;
    if (path != null) await _store.discard(path);
  }

  static ScannerState _withProblem(ScannerState base, ScanProblem? problem) =>
      ScannerState(
        phase: base.phase,
        imagePath: base.imagePath,
        recognizedText: base.recognizedText,
        problem: problem,
      );

  /// At least one word: ML Kit can return stray symbols for a photo without
  /// text.
  static bool _isReadable(String text) => text.contains(RegExp('[A-Za-z]{2}'));
}
