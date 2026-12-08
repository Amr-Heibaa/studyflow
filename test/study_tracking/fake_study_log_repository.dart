import 'dart:async';

import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/models/models.dart';

/// In-memory [StudyLogRepository] for tests and for UI work before the
/// Firestore implementation (SF-027) exists. It only stores logs; it does not
/// touch tasks, sessions or planner state.
final class FakeStudyLogRepository implements StudyLogRepository {
  FakeStudyLogRepository({Iterable<StudyLog> seed = const []}) {
    for (final log in seed) {
      _logs[log.id] = log;
    }
  }

  final Map<String, StudyLog> _logs = {};
  final _changes = StreamController<void>.broadcast();

  /// Number of calls to [recordStudySession], including no-op retries.
  int recordCalls = 0;

  List<StudyLog> get values => List.unmodifiable(_sorted(_logs.values));

  @override
  Stream<List<StudyLog>> watchLogs({
    DateTime? from,
    DateTime? until,
    String? taskId,
  }) => Stream.multi((controller) {
    List<StudyLog> visible() {
      final start = from?.toUtc();
      final end = until?.toUtc();
      return List.unmodifiable(
        _sorted(
          _logs.values.where(
            (log) =>
                (start == null || !log.studiedAt.isBefore(start)) &&
                (end == null || log.studiedAt.isBefore(end)) &&
                (taskId == null || log.taskId == taskId),
          ),
        ),
      );
    }

    final subscription = _changes.stream.listen(
      (_) => controller.add(visible()),
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
    controller.add(visible());
  });

  @override
  Future<StudyLogWriteResult> recordStudySession(StudyLog log) async {
    recordCalls++;
    if (_logs.containsKey(log.id)) {
      return StudyLogWriteResult.alreadyRecorded;
    }
    _logs[log.id] = log;
    _changes.add(null);
    return StudyLogWriteResult.recorded;
  }

  Future<void> close() => _changes.close();

  static List<StudyLog> _sorted(Iterable<StudyLog> logs) =>
      logs.toList()..sort((left, right) {
        final byTime = left.studiedAt.compareTo(right.studiedAt);
        return byTime != 0 ? byTime : left.id.compareTo(right.id);
      });
}
