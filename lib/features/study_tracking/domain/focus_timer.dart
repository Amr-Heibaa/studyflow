/// Pure focus-timer state (SF-022, S21). No Flutter, no ticking.
///
/// Elapsed time is computed from clock instants, never by counting ticks, so
/// the timer stays correct when the app is paused, backgrounded or its
/// widgets are rebuilt: whatever happens in between, `elapsedAt(now)` reads
/// the clock again. A clock that moves backwards never produces negative
/// time.
library;

enum FocusTimerStatus { ready, running, paused, finished }

final class FocusTimerState {
  const FocusTimerState._({
    required this.status,
    required this.target,
    required this.accumulated,
    required this.runningSince,
  });

  /// A new timer that has not started yet. [target] must be positive.
  factory FocusTimerState.ready(Duration target) {
    if (target <= Duration.zero) {
      throw ArgumentError.value(target, 'target', 'must be positive');
    }
    return FocusTimerState._(
      status: FocusTimerStatus.ready,
      target: target,
      accumulated: Duration.zero,
      runningSince: null,
    );
  }

  final FocusTimerStatus status;

  /// Planned focus length (the countdown starts here).
  final Duration target;

  /// Focus time collected before the current running stretch.
  final Duration accumulated;

  /// When the current running stretch began; `null` unless running.
  final DateTime? runningSince;

  bool get isReady => status == FocusTimerStatus.ready;
  bool get isRunning => status == FocusTimerStatus.running;
  bool get isPaused => status == FocusTimerStatus.paused;
  bool get isFinished => status == FocusTimerStatus.finished;

  /// Started and not finished yet: leaving now would lose focus time.
  bool get hasUnsavedTime => isRunning || isPaused;

  /// Total focused time at [now].
  Duration elapsedAt(DateTime now) {
    final since = runningSince;
    if (since == null) return accumulated;
    final stretch = now.difference(since);
    return accumulated + (stretch.isNegative ? Duration.zero : stretch);
  }

  /// Countdown value at [now]; never below zero.
  Duration remainingAt(DateTime now) {
    final left = target - elapsedAt(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// Share of [target] done at [now], from 0 to 1.
  double progressAt(DateTime now) {
    final fraction =
        elapsedAt(now).inMilliseconds / target.inMilliseconds.toDouble();
    return fraction.clamp(0.0, 1.0);
  }

  bool targetReachedAt(DateTime now) => elapsedAt(now) >= target;

  FocusTimerState start(DateTime now) {
    _expect(FocusTimerStatus.ready, 'start');
    return _running(now);
  }

  FocusTimerState pause(DateTime now) {
    _expect(FocusTimerStatus.running, 'pause');
    return FocusTimerState._(
      status: FocusTimerStatus.paused,
      target: target,
      accumulated: elapsedAt(now),
      runningSince: null,
    );
  }

  FocusTimerState resume(DateTime now) {
    _expect(FocusTimerStatus.paused, 'resume');
    return _running(now);
  }

  /// Freezes the elapsed time. Allowed while running or paused.
  FocusTimerState finish(DateTime now) {
    if (!hasUnsavedTime) {
      throw StateError('Cannot finish a timer that is ${status.name}.');
    }
    return FocusTimerState._(
      status: FocusTimerStatus.finished,
      target: target,
      accumulated: elapsedAt(now),
      runningSince: null,
    );
  }

  FocusTimerState _running(DateTime now) => FocusTimerState._(
    status: FocusTimerStatus.running,
    target: target,
    accumulated: accumulated,
    runningSince: now,
  );

  void _expect(FocusTimerStatus expected, String action) {
    if (status != expected) {
      throw StateError('Cannot $action a timer that is ${status.name}.');
    }
  }
}

/// Whole minutes to log for [elapsed], rounded to the nearest minute.
/// Less than 30 seconds rounds to 0, which means "nothing to log".
int loggableMinutes(Duration elapsed) => (elapsed.inSeconds / 60).round();
