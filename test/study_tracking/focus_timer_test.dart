import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/study_tracking/domain/focus_timer.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 16, 10);
  DateTime at(int minutes, [int seconds = 0]) =>
      t0.add(Duration(minutes: minutes, seconds: seconds));

  group('FocusTimerState', () {
    test('starts ready with the full target remaining', () {
      final timer = FocusTimerState.ready(const Duration(minutes: 50));

      expect(timer.isReady, isTrue);
      expect(timer.hasUnsavedTime, isFalse);
      expect(timer.elapsedAt(at(5)), Duration.zero);
      expect(timer.remainingAt(at(5)), const Duration(minutes: 50));
    });

    test('rejects a non-positive target', () {
      expect(() => FocusTimerState.ready(Duration.zero), throwsArgumentError);
    });

    test('counts only running stretches across pause and resume', () {
      var timer = FocusTimerState.ready(const Duration(minutes: 50));
      timer = timer.start(at(0));
      timer = timer.pause(at(10));
      expect(timer.elapsedAt(at(30)), const Duration(minutes: 10));

      timer = timer.resume(at(30));
      expect(timer.elapsedAt(at(35)), const Duration(minutes: 15));
      expect(timer.remainingAt(at(35)), const Duration(minutes: 35));
      expect(timer.progressAt(at(35)), closeTo(0.3, 0.0001));
    });

    test('elapsed time follows the clock with no ticks in between', () {
      // Simulates the app being in the background: nothing happens between
      // start and the next read, yet the full time is counted.
      final timer = FocusTimerState.ready(const Duration(minutes: 50))
          .start(at(0));

      expect(
        timer.elapsedAt(at(42, 30)),
        const Duration(minutes: 42, seconds: 30),
      );
    });

    test('a clock that moves backwards never gives negative time', () {
      final timer = FocusTimerState.ready(const Duration(minutes: 50))
          .start(at(10));

      expect(timer.elapsedAt(at(5)), Duration.zero);
    });

    test('remaining stops at zero and the target is reported reached', () {
      final timer = FocusTimerState.ready(const Duration(minutes: 25))
          .start(at(0));

      expect(timer.remainingAt(at(40)), Duration.zero);
      expect(timer.targetReachedAt(at(40)), isTrue);
      expect(timer.progressAt(at(40)), 1.0);
      expect(timer.elapsedAt(at(40)), const Duration(minutes: 40));
    });

    test('finish freezes the elapsed time', () {
      final finished = FocusTimerState.ready(const Duration(minutes: 50))
          .start(at(0))
          .finish(at(20));

      expect(finished.isFinished, isTrue);
      expect(finished.hasUnsavedTime, isFalse);
      expect(finished.elapsedAt(at(90)), const Duration(minutes: 20));
    });

    test('rejects actions that do not fit the current status', () {
      final ready = FocusTimerState.ready(const Duration(minutes: 50));
      expect(() => ready.pause(at(1)), throwsStateError);
      expect(() => ready.resume(at(1)), throwsStateError);
      expect(() => ready.finish(at(1)), throwsStateError);

      final running = ready.start(at(0));
      expect(() => running.start(at(1)), throwsStateError);
      expect(() => running.finish(at(1)).finish(at(2)), throwsStateError);
    });
  });

  group('loggableMinutes', () {
    test('rounds to the nearest whole minute', () {
      expect(loggableMinutes(const Duration(seconds: 29)), 0);
      expect(loggableMinutes(const Duration(seconds: 30)), 1);
      expect(loggableMinutes(const Duration(minutes: 24, seconds: 40)), 25);
      expect(loggableMinutes(const Duration(minutes: 50)), 50);
    });
  });
}
