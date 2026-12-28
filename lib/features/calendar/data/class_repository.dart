import '../../../models/timetable_class.dart';

/// Owner-scoped recurring timetable persistence contract
/// (`users/{uid}/classes`).
///
/// Implementations own authentication scoping, timestamp mapping, validation
/// and storage failures. Every add, update or delete is planning-affecting and
/// increments `plannerState/current.inputRevision` in the same write.
/// Conflict checks between classes belong to SF-014, not to this contract.
abstract interface class ClassRepository {
  /// Watches classes ordered by weekday, start minute, then document ID.
  Stream<List<TimetableClass>> watchClasses();

  Future<void> add(TimetableClass timetableClass);

  Future<void> update(TimetableClass timetableClass);

  /// Removes a recurring class. Past study history does not reference
  /// classes, so this is a hard delete.
  Future<void> delete(String classId);
}
