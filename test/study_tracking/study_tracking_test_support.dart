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
  bool _failNext = false;

  void release() => _gate.complete();

  void fail() {
    _failNext = true;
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
    if (_failNext) {
      _failNext = false;
      throw StateError('simulated network failure');
    }
    if (stored.any((existing) => existing.id == log.id)) {
      return StudyLogWriteResult.alreadyRecorded;
    }
    stored.add(log);
    return StudyLogWriteResult.recorded;
  }
}
