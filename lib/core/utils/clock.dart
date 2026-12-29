/// The current time, so tests can use a fixed one.
abstract interface class Clock {
  /// Returns the time now.
  DateTime now();
}

/// The real device time.
class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

/// A fixed time for tests.
class FixedClock implements Clock {
  const FixedClock(this.fixedNow);

  /// The time it always returns.
  final DateTime fixedNow;

  @override
  DateTime now() => fixedNow;
}
