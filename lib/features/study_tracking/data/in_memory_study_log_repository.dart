import 'dart:async';

import '../../../models/study_log.dart';
import 'study_log_repository.dart';
import 'study_log_repository_failure.dart';

/// In-memory [StudyLogRepository] for tests and local experiments. Logs live
/// only while the process runs and change no task, session or planner state.
/// The app uses `FirebaseStudyLogRepository` since SF-027 (SFP-31).
final class InMemoryStudyLogRepository implements StudyLogRepository {
  final Map<String, StudyLog> _logs = {};
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<List<StudyLog>> watchLogs({
    DateTime? from,
    DateTime? until,
    String? taskId,
  }) => Stream.multi((controller) {
    List<StudyLog> visible() {
      final start = from?.toUtc();
      final end = until?.toUtc();
      final result =
          _logs.values
              .where(
                (log) =>
                    (start == null || !log.studiedAt.isBefore(start)) &&
                    (end == null || log.studiedAt.isBefore(end)) &&
                    (taskId == null || log.taskId == taskId),
              )
              .toList()
            ..sort((left, right) {
              final byTime = left.studiedAt.compareTo(right.studiedAt);
              return byTime != 0 ? byTime : left.id.compareTo(right.id);
            });
      return List.unmodifiable(result);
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
    if (!log.isWithinRecordingLimits) {
      throw const StudyLogRepositoryFailure(
        StudyLogRepositoryError.minutesOutOfRange,
      );
    }
    if (_logs.containsKey(log.id)) return StudyLogWriteResult.alreadyRecorded;
    _logs[log.id] = log;
    _changes.add(null);
    return StudyLogWriteResult.recorded;
  }

  Future<void> close() => _changes.close();
}
