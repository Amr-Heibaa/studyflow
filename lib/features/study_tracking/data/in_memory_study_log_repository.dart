import 'dart:async';

import '../../../models/study_log.dart';
import 'study_log_repository.dart';

/// TEMPORARY in-memory [StudyLogRepository] (SF-022: "use mock log repository
/// initially"). Logs live only while the app runs and do not change tasks,
/// sessions or planner state. SF-027 (SFP-31) replaces it with the Firestore
/// transaction behind `studyLogRepositoryProvider`.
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
    if (_logs.containsKey(log.id)) return StudyLogWriteResult.alreadyRecorded;
    _logs[log.id] = log;
    _changes.add(null);
    return StudyLogWriteResult.recorded;
  }

  Future<void> close() => _changes.close();
}
