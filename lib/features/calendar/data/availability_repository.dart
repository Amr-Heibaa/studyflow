import '../../../models/availability_override.dart';
import '../../../models/local_date.dart';
import '../../../models/study_availability.dart';

/// Owner-scoped availability persistence contract
/// (`users/{uid}/availability/weekly` and `users/{uid}/availabilityOverrides`).
///
/// Implementations own authentication scoping, timestamp mapping, validation
/// and storage failures. Every write is planning-affecting and increments
/// `plannerState/current.inputRevision` in the same write.
abstract interface class AvailabilityRepository {
  /// Watches the weekly schedule. Emits [StudyAvailability.empty] while no
  /// document exists (new accounts start with no free time).
  Stream<StudyAvailability> watchAvailability();

  /// Watches overrides with `from <= localDate < until`, ordered by date.
  /// The planner asks for its seven-day horizon.
  Stream<List<AvailabilityOverride>> watchOverrides({
    required LocalDate from,
    required LocalDate until,
  });

  Future<void> updateWeekly(StudyAvailability availability);

  /// Creates or replaces the override for `override.localDate`.
  Future<void> saveOverride(AvailabilityOverride override);

  /// Removes the override for [localDate] so the weekly schedule applies
  /// again. Does nothing if there is none.
  Future<void> deleteOverride(LocalDate localDate);
}
