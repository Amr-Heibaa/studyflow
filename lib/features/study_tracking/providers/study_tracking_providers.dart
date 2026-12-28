import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../../../core/utils/account_data.dart';
import '../../../core/utils/clock.dart';
import '../../../models/study_log.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/firebase_study_log_repository.dart';
import '../data/study_log_repository.dart';
import '../data/study_log_repository_failure.dart';
import '../domain/focus_timer.dart';

typedef StudyLogIdGenerator = String Function();
typedef StudyLogRepositoryFactory = StudyLogRepository Function(String uid);

Duration? _noRetry(int retryCount, Object error) => null;

/// Time source for the focus timer and manual logs. Tests override it.
final studyTrackingClockProvider = Provider<Clock>(
  (ref) => const SystemClock(),
);

/// IDs for standalone logs (no planned session). Letters and digits only, so
/// an ID can never start with `StudyLog.sessionIdPrefix`.
final studyLogIdGeneratorProvider = Provider<StudyLogIdGenerator>((ref) {
  final random = Random.secure();
  const alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  return () => List.generate(
    20,
    (_) => alphabet[random.nextInt(alphabet.length)],
  ).join();
});

final studyLogRepositoryFactoryProvider = Provider<StudyLogRepositoryFactory>((
  ref,
) {
  final firestore = ref.watch(firestoreProvider);
  final clock = ref.watch(studyTrackingClockProvider);
  return (uid) => FirebaseStudyLogRepository(firestore, clock, uid: uid);
});

/// The signed-in student's study log repository (SF-027): Firestore, with the
/// "Record study" transaction. Its paths are fixed to one uid, so a save that
/// keeps this repository can only reach its own account (D-044).
final studyLogRepositoryProvider = Provider<StudyLogRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) {
    throw const StudyLogRepositoryFailure(StudyLogRepositoryError.signedOut);
  }
  return ref.watch(studyLogRepositoryFactoryProvider)(uid);
});

/// One account's study logs, oldest first (SFP-48). Invalidate it to retry.
final studyLogsOf = StreamProvider.autoDispose
    .family<List<StudyLog>, StudyLogRepository>(
      (ref, repository) => repository.watchLogs(),
      retry: _noRetry,
    );

/// The signed-in student's study logs. Actual study time comes only from
/// these logs (D-040). Retry with `ref.invalidate(studyLogsOf)`.
final studyLogsProvider = Provider.autoDispose<AsyncValue<List<StudyLog>>>(
  (ref) => watchAccountData(ref, studyLogRepositoryProvider, studyLogsOf.call),
);

/// Outcome of one save request.
enum StudyLogSaveOutcome {
  /// The log was new and is now stored.
  recorded,

  /// The same log ID was already stored; nothing changed.
  alreadyRecorded,

  /// A save is still running; this request sent nothing.
  busy,

  /// The repository failed; nothing is known to be stored. Retrying with the
  /// same log ID is safe.
  failed,
}

final studyLogControllerProvider =
    NotifierProvider.autoDispose<StudyLogController, AsyncValue<void>>(
      StudyLogController.new,
      retry: _noRetry,
    );

/// Sends manual logs (S22) to the repository, one request at a time.
class StudyLogController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() {
    ref.watch(currentUidProvider);
    return const AsyncData(null);
  }

  Future<StudyLogSaveOutcome> record(StudyLog log) async {
    if (state.isLoading) return StudyLogSaveOutcome.busy;
    state = const AsyncLoading();
    final ref = this.ref; // Unmounted once the account changes.
    try {
      // Bound to this account before the first await (D-044).
      final repository = ref.read(studyLogRepositoryProvider);
      final result = await repository.recordStudySession(log);
      if (ref.mounted) state = const AsyncData(null);
      return result == StudyLogWriteResult.recorded
          ? StudyLogSaveOutcome.recorded
          : StudyLogSaveOutcome.alreadyRecorded;
    } on Object catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return StudyLogSaveOutcome.failed;
    }
  }
}

/// What one focus timer is for. Equal targets share one timer.
final class FocusTimerTarget {
  const FocusTimerTarget({
    required this.taskId,
    required this.courseId,
    required this.minutes,
    this.sessionId,
  });

  final String taskId;
  final String courseId;

  /// The planned session this timer studies for (SF-028), or `null` for a
  /// standalone timer. A session timer logs with
  /// `StudyLog.idForSession(sessionId)`, so the session is logged at most
  /// once, by the timer or by a manual log.
  final String? sessionId;

  /// Planned focus length; must be positive.
  final int minutes;

  @override
  bool operator ==(Object other) =>
      other is FocusTimerTarget &&
      other.taskId == taskId &&
      other.courseId == courseId &&
      other.minutes == minutes &&
      other.sessionId == sessionId;

  @override
  int get hashCode => Object.hash(taskId, courseId, minutes, sessionId);
}

/// Timer state plus the save status shown on S21.
final class FocusTimerView {
  const FocusTimerView({
    required this.timer,
    this.saving = false,
    this.loggedMinutes,
    this.error,
    this.alreadyLogged = false,
  });

  final FocusTimerState timer;

  /// Why the last finish failed; shown with [studyLogErrorMessage].
  final Object? error;

  /// The finish found its log already stored (the session was logged
  /// before, or an earlier attempt had saved it); nothing was added.
  final bool alreadyLogged;

  /// A finish request is waiting for the repository.
  final bool saving;

  /// Minutes stored by the finished session; `null` until then.
  final int? loggedMinutes;
}

/// Result of [FocusTimerController.finish].
enum FocusFinishOutcome {
  /// One log was written for this timer run.
  recorded,

  /// The log already existed (retry after an unclear failure, or a second
  /// finish); nothing new was written.
  alreadyRecorded,

  /// Under one minute of focus: nothing to log. The timer stays paused.
  tooShort,

  /// Over [StudyLog.maxTimerMinutes]: one timer log cannot hold it (D-053).
  /// Nothing was written and the time is never cut down; the timer stays
  /// paused so the student can log the real time by hand.
  tooLong,

  /// A finish is already saving; this request sent nothing.
  busy,

  /// The save failed. The timer stays paused and a retry reuses the same
  /// log ID, so it can never create a second log.
  failed,
}

final focusTimerControllerProvider = NotifierProvider.autoDispose
    .family<FocusTimerController, FocusTimerView, FocusTimerTarget>(
      FocusTimerController.new,
    );

/// Focus timer for S21 (SF-022). Time comes from [studyTrackingClockProvider]
/// at every action, so app pauses and rebuilds cannot lose focus time.
/// Explicit [finish] is the only way a log is produced, and a timer run
/// produces at most one log command.
class FocusTimerController extends Notifier<FocusTimerView> {
  FocusTimerController(this.target);

  final FocusTimerTarget target;

  /// Created on the first finish attempt and reused by every retry.
  String? _logId;

  @override
  FocusTimerView build() {
    ref.watch(currentUidProvider);
    _logId = null;
    return FocusTimerView(
      timer: FocusTimerState.ready(Duration(minutes: target.minutes)),
    );
  }

  DateTime _now() => ref.read(studyTrackingClockProvider).now();

  void start() {
    if (!state.timer.isReady || state.saving) return;
    state = FocusTimerView(timer: state.timer.start(_now()));
  }

  void pause() {
    if (!state.timer.isRunning || state.saving) return;
    state = FocusTimerView(timer: state.timer.pause(_now()));
  }

  void resume() {
    if (!state.timer.isPaused || state.saving) return;
    state = FocusTimerView(timer: state.timer.resume(_now()));
  }

  Future<FocusFinishOutcome> finish() async {
    final ref = this.ref; // Unmounted once the account changes.
    if (state.saving) return FocusFinishOutcome.busy;
    if (state.timer.isFinished) return FocusFinishOutcome.alreadyRecorded;
    if (!state.timer.hasUnsavedTime) return FocusFinishOutcome.tooShort;

    final now = _now();
    final stopped = state.timer.isRunning
        ? state.timer.pause(now)
        : state.timer;
    final minutes = loggableMinutes(stopped.elapsedAt(now));
    if (minutes < 1) {
      state = FocusTimerView(timer: stopped);
      return FocusFinishOutcome.tooShort;
    }
    if (minutes > StudyLog.maxTimerMinutes) {
      state = FocusTimerView(timer: stopped);
      return FocusFinishOutcome.tooLong;
    }

    final sessionId = target.sessionId;
    final logId = _logId ??= sessionId == null
        ? ref.read(studyLogIdGeneratorProvider)()
        : StudyLog.idForSession(sessionId);
    final log = StudyLog(
      id: logId,
      taskId: target.taskId,
      courseId: target.courseId,
      sessionId: sessionId,
      studiedAt: now,
      actualMinutes: minutes,
      method: StudyLogMethod.timer,
      createdAt: now,
    );
    state = FocusTimerView(timer: stopped, saving: true);
    try {
      // Bound to this account before the first await (D-044).
      final repository = ref.read(studyLogRepositoryProvider);
      final result = await repository.recordStudySession(log);
      final recorded = result == StudyLogWriteResult.recorded;
      if (ref.mounted) {
        state = FocusTimerView(
          timer: stopped.finish(now),
          loggedMinutes: recorded ? minutes : null,
          alreadyLogged: !recorded,
        );
      }
      return recorded
          ? FocusFinishOutcome.recorded
          : FocusFinishOutcome.alreadyRecorded;
    } on Object catch (error) {
      if (ref.mounted) state = FocusTimerView(timer: stopped, error: error);
      return FocusFinishOutcome.failed;
    }
  }
}
