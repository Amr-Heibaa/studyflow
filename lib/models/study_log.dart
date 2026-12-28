import 'model_date_codec.dart';
import 'model_parsing.dart';
import 'model_validation_exception.dart';

const _unset = Object();

/// How a study log was recorded.
enum StudyLogMethod { timer, manual }

/// One finished piece of study, stored under `users/{uid}/studyLogs/{logId}`
/// (SF-006, docs/DATABASE_DESIGN.md).
///
/// Logs are create-only history: they are never edited or deleted after they
/// are written. Writing a log decrements the task's `remainingMinutes` in the
/// same transaction (SF-027); this model only carries the data.
///
/// Identity contract (idempotency):
/// * A log for a planned session must use [StudyLog.idForSession], so one
///   session can produce at most one log, even if "Finish" is pressed twice or
///   the write is retried.
/// * A standalone log (no session) uses a unique ID generated once by the
///   caller when the student starts the save, and reused on every retry of
///   that same save.
final class StudyLog {
  factory StudyLog({
    required String id,
    required String taskId,
    required String courseId,
    String? sessionId,
    required DateTime studiedAt,
    required int actualMinutes,
    required StudyLogMethod method,
    String? notes,
    required DateTime createdAt,
  }) {
    final errors = validateFields(
      id: id,
      taskId: taskId,
      courseId: courseId,
      sessionId: sessionId,
      studiedAt: studiedAt,
      actualMinutes: actualMinutes,
      notes: notes,
      createdAt: createdAt,
    );
    if (errors.isNotEmpty) {
      throw ModelValidationException('StudyLog', List.unmodifiable(errors));
    }
    return StudyLog._(
      id: id,
      taskId: taskId,
      courseId: courseId,
      sessionId: sessionId,
      studiedAt: studiedAt.toUtc(),
      actualMinutes: actualMinutes,
      method: method,
      notes: notes,
      createdAt: createdAt.toUtc(),
    );
  }

  const StudyLog._({
    required this.id,
    required this.taskId,
    required this.courseId,
    required this.sessionId,
    required this.studiedAt,
    required this.actualMinutes,
    required this.method,
    required this.notes,
    required this.createdAt,
  });

  factory StudyLog.fromMap({
    required String id,
    required Map<String, Object?> map,
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) => StudyLog(
    id: id,
    taskId: readString(map, 'taskId'),
    courseId: readString(map, 'courseId'),
    sessionId: readOptionalString(map, 'sessionId'),
    studiedAt: readDateTime(map, 'studiedAt', dateCodec),
    actualMinutes: readInt(map, 'actualMinutes'),
    method: readEnum(map, 'method', StudyLogMethod.values),
    notes: readOptionalString(map, 'notes'),
    createdAt: readDateTime(map, 'createdAt', dateCodec),
  );

  /// Most minutes one new manual log may record (D-053).
  static const maxManualMinutes = 600;

  /// Most minutes one new timer log may record (D-053): 24 hours.
  static const maxTimerMinutes = 1440;

  /// The creation limit for [method]. Enforced when a log is recorded (app,
  /// repository and Firestore rules), not when an existing log is read, so
  /// history is never rejected or rewritten.
  static int maxMinutesFor(StudyLogMethod method) => switch (method) {
    StudyLogMethod.manual => maxManualMinutes,
    StudyLogMethod.timer => maxTimerMinutes,
  };

  /// Whether this log may be recorded as new under D-053's minute limits.
  bool get isWithinRecordingLimits =>
      actualMinutes >= 1 && actualMinutes <= maxMinutesFor(method);

  /// Prefix of every session-derived log ID.
  static const sessionIdPrefix = 'session_';

  /// The deterministic log ID for the planned session [sessionId].
  ///
  /// The same session always maps to the same log document, which is what
  /// makes recording idempotent.
  static String idForSession(String sessionId) {
    final errors = _sessionIdErrors(sessionId);
    if (errors.isNotEmpty) {
      throw ModelValidationException('StudyLog', List.unmodifiable(errors));
    }
    return '$sessionIdPrefix$sessionId';
  }

  final String id;
  final String taskId;
  final String courseId;

  /// The planned session this log completes, or `null` for a standalone log.
  final String? sessionId;

  /// When the studying happened (UTC). Statistics and "logs in range" queries
  /// use this instant.
  final DateTime studiedAt;

  /// Minutes actually studied; always greater than zero.
  final int actualMinutes;
  final StudyLogMethod method;
  final String? notes;
  final DateTime createdAt;

  bool get isForSession => sessionId != null;

  static List<String> validateFields({
    required String id,
    required String taskId,
    required String courseId,
    String? sessionId,
    required DateTime studiedAt,
    required int actualMinutes,
    String? notes,
    required DateTime createdAt,
  }) {
    final errors = <String>[];
    if (id.trim().isEmpty) errors.add('id is required');
    if (id.contains('/')) errors.add('id cannot contain "/"');
    if (taskId.trim().isEmpty) errors.add('taskId is required');
    if (courseId.trim().isEmpty) errors.add('courseId is required');
    if (sessionId != null) {
      final sessionErrors = _sessionIdErrors(sessionId);
      errors.addAll(sessionErrors);
      if (sessionErrors.isEmpty && id != '$sessionIdPrefix$sessionId') {
        errors.add('a session log id must be StudyLog.idForSession(sessionId)');
      }
    } else if (id.startsWith(sessionIdPrefix)) {
      errors.add('a standalone log id cannot use the session prefix');
    }
    if (actualMinutes <= 0) {
      errors.add('actualMinutes must be greater than zero');
    }
    if (notes != null && notes.trim().isEmpty) {
      errors.add('notes must be null or non-empty');
    }
    if (studiedAt.isAfter(createdAt)) {
      errors.add('studiedAt cannot be after createdAt');
    }
    return errors;
  }

  static List<String> _sessionIdErrors(String sessionId) => [
    if (sessionId.trim().isEmpty) 'sessionId must be null or non-empty',
    if (sessionId.contains('/')) 'sessionId cannot contain "/"',
  ];

  Map<String, Object?> toMap({
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) => <String, Object?>{
    'taskId': taskId,
    'courseId': courseId,
    'sessionId': sessionId,
    'studiedAt': dateCodec.encode(studiedAt),
    'actualMinutes': actualMinutes,
    'method': method.name,
    'notes': notes,
    'createdAt': dateCodec.encode(createdAt),
  };

  /// Builds a corrected copy before the log is saved. Saved logs are never
  /// updated in storage.
  StudyLog copyWith({
    String? id,
    String? taskId,
    String? courseId,
    Object? sessionId = _unset,
    DateTime? studiedAt,
    int? actualMinutes,
    StudyLogMethod? method,
    Object? notes = _unset,
    DateTime? createdAt,
  }) => StudyLog(
    id: id ?? this.id,
    taskId: taskId ?? this.taskId,
    courseId: courseId ?? this.courseId,
    sessionId: identical(sessionId, _unset)
        ? this.sessionId
        : sessionId as String?,
    studiedAt: studiedAt ?? this.studiedAt,
    actualMinutes: actualMinutes ?? this.actualMinutes,
    method: method ?? this.method,
    notes: identical(notes, _unset) ? this.notes : notes as String?,
    createdAt: createdAt ?? this.createdAt,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StudyLog &&
          id == other.id &&
          taskId == other.taskId &&
          courseId == other.courseId &&
          sessionId == other.sessionId &&
          studiedAt == other.studiedAt &&
          actualMinutes == other.actualMinutes &&
          method == other.method &&
          notes == other.notes &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    taskId,
    courseId,
    sessionId,
    studiedAt,
    actualMinutes,
    method,
    notes,
    createdAt,
  );
}
