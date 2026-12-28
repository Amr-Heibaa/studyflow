import '../../../models/study_log.dart';

/// Result of [StudyLogRepository.recordStudySession].
enum StudyLogWriteResult {
  /// The log was new and has been written.
  recorded,

  /// A log with the same ID already existed; nothing changed (idempotent).
  alreadyRecorded,
}

/// Owner-scoped study log persistence contract (SF-006).
///
/// Implementations own authentication scoping and timestamp mapping. The
/// Firestore implementation (SF-027) records a log in one transaction: if the
/// log ID already exists it is a no-op; otherwise it writes the log, sets the
/// task's `remainingMinutes = max(0, remaining - actualMinutes)`, marks the
/// linked session `completed` when [StudyLog.sessionId] is set, and bumps
/// `plannerState.inputRevision` once. It never marks the task completed.
///
/// Logs are create-only: there is no update or delete operation.
abstract interface class StudyLogRepository {
  /// Watches logs ordered by [StudyLog.studiedAt], then by ID.
  ///
  /// [from] is inclusive and [until] is exclusive. [taskId] limits the result
  /// to one task.
  Stream<List<StudyLog>> watchLogs({
    DateTime? from,
    DateTime? until,
    String? taskId,
  });

  /// Records [log] once. Calling it again with the same log ID returns
  /// [StudyLogWriteResult.alreadyRecorded] and changes nothing.
  Future<StudyLogWriteResult> recordStudySession(StudyLog log);
}
