import 'dart:async';

import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/models/models.dart';

/// A clock tests move by hand, to simulate time passing while the app is in
/// the background or between frames.
final class MutableClock implements Clock {
  MutableClock(this.current);

  DateTime current;

  @override
  DateTime now() => current;

  void advance(Duration by) => current = current.add(by);
}

/// Holds every save until [release] (or [fail]) is called, to test what
/// happens when the student taps again while a save is still running.
final class GatedStudyLogRepository implements StudyLogRepository {
  final List<StudyLog> stored = [];
  int calls = 0;
  Completer<void> _gate = Completer<void>();
  Object? _failNext;

  void release() => _gate.complete();

  /// Lets the waiting save fail with [error].
  void fail([Object error = const _SimulatedFailure()]) {
    _failNext = error;
    _gate.complete();
  }

  @override
  Stream<List<StudyLog>> watchLogs({
    DateTime? from,
    DateTime? until,
    String? taskId,
  }) => Stream.value(List.unmodifiable(stored));

  @override
  Future<StudyLogWriteResult> recordStudySession(StudyLog log) async {
    calls++;
    await _gate.future;
    _gate = Completer<void>();
    final failure = _failNext;
    if (failure != null) {
      _failNext = null;
      throw failure;
    }
    if (stored.any((existing) => existing.id == log.id)) {
      return StudyLogWriteResult.alreadyRecorded;
    }
    stored.add(log);
    return StudyLogWriteResult.recorded;
  }
}

final class _SimulatedFailure implements Exception {
  const _SimulatedFailure();

  @override
  String toString() => 'simulated network failure';
}
