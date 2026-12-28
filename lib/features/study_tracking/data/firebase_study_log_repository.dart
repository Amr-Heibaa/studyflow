import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/firestore_date_codec.dart';
import '../../../core/utils/clock.dart';
import '../../../models/academic_task.dart';
import '../../../models/model_validation_exception.dart';
import '../../../models/study_log.dart';
import '../../../models/study_session.dart';
import '../../planner/data/planner_firestore_codec.dart';
import 'study_log_repository.dart';
import 'study_log_repository_failure.dart';

/// Firestore study logs for one authenticated student (SF-027).
///
/// [recordStudySession] runs one transaction (docs/DATABASE_DESIGN.md,
/// "Record study"; D-036, D-040):
/// * the log ID already exists → nothing is written (idempotent);
/// * otherwise the log is written, the task's
///   `remainingMinutes = max(0, remaining − actualMinutes)`, a linked
///   `planned` session becomes `completed`, and `plannerState.inputRevision`
///   is incremented once.
///
/// The task's status and `completedAt` are never changed, so logging time
/// never completes a task and a log against a completed task cannot reopen
/// it. Any failure rolls the whole transaction back and is surfaced as a
/// [StudyLogRepositoryFailure].
final class FirebaseStudyLogRepository implements StudyLogRepository {
  FirebaseStudyLogRepository(
    this._firestore,
    this._clock, {
    required String uid,
  }) : _uid = uid {
    if (uid.trim().isEmpty) {
      throw const StudyLogRepositoryFailure(StudyLogRepositoryError.signedOut);
    }
  }

  final FirebaseFirestore _firestore;
  final Clock _clock;
  final String _uid;

  DocumentReference<Map<String, dynamic>> get _userRef =>
      _firestore.collection('users').doc(_uid);

  CollectionReference<Map<String, dynamic>> get _logsRef =>
      _userRef.collection('studyLogs');

  DocumentReference<Map<String, dynamic>> get _plannerStateRef =>
      _userRef.collection('plannerState').doc('current');

  @override
  Stream<List<StudyLog>> watchLogs({
    DateTime? from,
    DateTime? until,
    String? taskId,
  }) {
    // Only the single-field `studiedAt` index is used; the task filter runs
    // on the client so no composite index is needed.
    Query<Map<String, dynamic>> query = _logsRef;
    if (from != null) {
      query = query.where(
        'studiedAt',
        isGreaterThanOrEqualTo: Timestamp.fromDate(from.toUtc()),
      );
    }
    if (until != null) {
      query = query.where(
        'studiedAt',
        isLessThan: Timestamp.fromDate(until.toUtc()),
      );
    }
    query = query.orderBy('studiedAt');

    // Not an async* generator: a cancelled one keeps its Firestore listener
    // until the next event (SFP-46).
    return query
        .snapshots()
        .map((snapshot) {
          final logs =
              snapshot.docs
                  .map(
                    (document) => StudyLog.fromMap(
                      id: document.id,
                      map: document.data(),
                      dateCodec: firestoreDateCodec,
                    ),
                  )
                  .where((log) => taskId == null || log.taskId == taskId)
                  .toList()
                ..sort(_compareLogs);
          return List<StudyLog>.unmodifiable(logs);
        })
        .transform(
          StreamTransformer.fromHandlers(
            // The first error ends the stream; closing also cancels the source.
            handleError: (error, stackTrace, sink) => sink
              ..addError(_mapWatchError(error), stackTrace)
              ..close(),
          ),
        );
  }

  @override
  Future<StudyLogWriteResult> recordStudySession(StudyLog log) async {
    if (!log.isWithinRecordingLimits) {
      throw const StudyLogRepositoryFailure(
        StudyLogRepositoryError.minutesOutOfRange,
      );
    }
    final logRef = _logsRef.doc(log.id);
    final taskRef = _userRef.collection('tasks').doc(log.taskId);
    final sessionId = log.sessionId;
    final sessionRef = sessionId == null
        ? null
        : _userRef.collection('studySessions').doc(sessionId);
    try {
      int? deniedRevision;
      FirebaseException? deniedError;
      for (var attempt = 0; ; attempt++) {
        int? attemptedRevision;
        try {
          return await _firestore.runTransaction((transaction) async {
            attemptedRevision = null;
            // The hardened rules can refuse a stale concurrent workload
            // update before the Android SDK retries. Re-read the same owner's
            // revision inside a fresh transaction before retrying any write.
            final denied = deniedRevision;
            final retryState = denied == null
                ? null
                : await transaction.get(_plannerStateRef);
            if (retryState != null) {
              final latest = retryState.data()?['inputRevision'];
              if (latest is! int || latest <= denied!) throw deniedError!;
            }
            // All reads first, as Firestore transactions require.
            final logSnapshot = await transaction.get(logRef);
            if (logSnapshot.exists) return StudyLogWriteResult.alreadyRecorded;
            final taskSnapshot = await transaction.get(taskRef);
            final plannerSnapshot =
                retryState ?? await transaction.get(_plannerStateRef);
            final sessionSnapshot = sessionRef == null
                ? null
                : await transaction.get(sessionRef);

            final task = _taskFrom(taskSnapshot);
            if (task.isDeleted) {
              throw const StudyLogRepositoryFailure(
                StudyLogRepositoryError.deletedTask,
              );
            }
            if (task.courseId != log.courseId) {
              throw const StudyLogRepositoryFailure(
                StudyLogRepositoryError.mismatchedLog,
              );
            }
            if (!plannerSnapshot.exists) {
              throw const StudyLogRepositoryFailure(
                StudyLogRepositoryError.accountSetupIncomplete,
              );
            }
            final session = sessionSnapshot == null
                ? null
                : _sessionFor(sessionSnapshot, log);

            if (session != null && session.status != SessionStatus.planned) {
              throw const StudyLogRepositoryFailure(
                StudyLogRepositoryError.sessionNotPlanned,
              );
            }
            final now = Timestamp.fromDate(_clock.now().toUtc());
            transaction.set(logRef, log.toMap(dateCodec: firestoreDateCodec));
            transaction.update(taskRef, {
              'remainingMinutes': math.max(
                0,
                task.remainingMinutes - log.actualMinutes,
              ),
              'updatedAt': now,
            });
            if (session != null && session.status == SessionStatus.planned) {
              transaction.update(sessionRef!, {
                'status': SessionStatus.completed.name,
                'updatedAt': now,
              });
            }
            transaction.update(_plannerStateRef, {
              'inputRevision': FieldValue.increment(1),
              'lastStudyLogId': log.id,
            });
            final revision = plannerSnapshot.data()?['inputRevision'];
            if (revision is int) attemptedRevision = revision;
            return StudyLogWriteResult.recorded;
          });
        } on FirebaseException catch (error) {
          // Retry only a denied commit after writes were queued, at most once.
          // The complete original operation is revalidated; rules stay strict.
          if (attempt != 0 ||
              error.code != 'permission-denied' ||
              attemptedRevision == null) {
            rethrow;
          }
          deniedRevision = attemptedRevision;
          deniedError = error;
        }
      }
    } on StudyLogRepositoryFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw _mapFirebaseFailure(error);
    } on FormatException {
      throw const StudyLogRepositoryFailure(
        StudyLogRepositoryError.invalidData,
      );
    } on ModelValidationException {
      throw const StudyLogRepositoryFailure(
        StudyLogRepositoryError.invalidData,
      );
    }
  }

  AcademicTask _taskFrom(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data();
    if (!snapshot.exists || data == null) {
      throw const StudyLogRepositoryFailure(
        StudyLogRepositoryError.taskNotFound,
      );
    }
    return AcademicTask.fromMap(
      id: snapshot.id,
      map: data,
      dateCodec: firestoreDateCodec,
    );
  }

  StudySession _sessionFor(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    StudyLog log,
  ) {
    final data = snapshot.data();
    if (!snapshot.exists || data == null) {
      throw const StudyLogRepositoryFailure(
        StudyLogRepositoryError.sessionNotFound,
      );
    }
    final session = decodeStudySession(snapshot.id, data);
    // Not the course: the task may have moved to another one since the plan
    // was accepted, and the log follows the task (SFP-38).
    if (session.taskId != log.taskId) {
      throw const StudyLogRepositoryFailure(
        StudyLogRepositoryError.mismatchedLog,
      );
    }
    return session;
  }

  static int _compareLogs(StudyLog left, StudyLog right) {
    final byTime = left.studiedAt.compareTo(right.studiedAt);
    return byTime != 0 ? byTime : left.id.compareTo(right.id);
  }
}

Object _mapWatchError(Object error) => switch (error) {
  FirebaseException() => _mapFirebaseFailure(error),
  FormatException() || ModelValidationException() =>
    const StudyLogRepositoryFailure(StudyLogRepositoryError.invalidData),
  _ => error,
};

StudyLogRepositoryFailure _mapFirebaseFailure(FirebaseException error) {
  final code = switch (error.code) {
    'permission-denied' => StudyLogRepositoryError.permissionDenied,
    'unauthenticated' => StudyLogRepositoryError.signedOut,
    'not-found' => StudyLogRepositoryError.taskNotFound,
    'unavailable' ||
    'deadline-exceeded' ||
    'network-request-failed' => StudyLogRepositoryError.unavailable,
    _ => StudyLogRepositoryError.unknown,
  };
  return StudyLogRepositoryFailure(code);
}
