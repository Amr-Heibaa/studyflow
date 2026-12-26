import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/clock.dart';
import '../../../models/study_log.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/in_memory_study_log_repository.dart';
import '../data/study_log_repository.dart';
import '../domain/focus_timer.dart';

typedef StudyLogIdGenerator = String Function();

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

/// The signed-in student's study log repository.
///
/// TEMPORARY (SF-022): an in-memory repository, rebuilt for each account.
/// SF-027 (SFP-31) replaces the body with the Firestore transaction
/// repository; screens and controllers do not change.
final studyLogRepositoryProvider = Provider<StudyLogRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) {
    throw StateError('Study logs need a signed-in student.');
  }
  final repository = InMemoryStudyLogRepository();
  ref.onDispose(repository.close);
  return repository;
});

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
      final result = await ref
          .read(studyLogRepositoryProvider)
          .recordStudySession(log);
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
  });

  final String taskId;
  final String courseId;

  /// Planned focus length; must be positive.
  final int minutes;

  @override
  bool operator ==(Object other) =>
      other is FocusTimerTarget &&
      other.taskId == taskId &&
      other.courseId == courseId &&
      other.minutes == minutes;

  @override
  int get hashCode => Object.hash(taskId, courseId, minutes);
}

/// Timer state plus the save status shown on S21.
final class FocusTimerView {
  const FocusTimerView({
    required this.timer,
    this.saving = false,
    this.loggedMinutes,
  });

  final FocusTimerState timer;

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

    final logId = _logId ??= ref.read(studyLogIdGeneratorProvider)();
    final log = StudyLog(
      id: logId,
      taskId: target.taskId,
      courseId: target.courseId,
      studiedAt: now,
      actualMinutes: minutes,
      method: StudyLogMethod.timer,
      createdAt: now,
    );
    state = FocusTimerView(timer: stopped, saving: true);
    try {
      final result = await ref
          .read(studyLogRepositoryProvider)
          .recordStudySession(log);
      if (ref.mounted) {
        state = FocusTimerView(
          timer: stopped.finish(now),
          loggedMinutes: minutes,
        );
      }
      return result == StudyLogWriteResult.recorded
          ? FocusFinishOutcome.recorded
          : FocusFinishOutcome.alreadyRecorded;
    } on Object {
      if (ref.mounted) state = FocusTimerView(timer: stopped);
      return FocusFinishOutcome.failed;
    }
  }
}
