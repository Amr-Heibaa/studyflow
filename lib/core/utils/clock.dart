/// Injected time source (SF-005).
///
/// Code that needs "now" asks a [Clock] instead of calling `DateTime.now()`
/// directly, so tests can pin the time and get the same result every run.
abstract interface class Clock {
  DateTime now();
}

/// Real device time. Used by the running app.
class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

/// A clock frozen at [fixedNow]. Used by tests and fixtures.
class FixedClock implements Clock {
  const FixedClock(this.fixedNow);

  final DateTime fixedNow;

  @override
  DateTime now() => fixedNow;
}
