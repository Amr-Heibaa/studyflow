import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/availability_override.dart';
import '../../../models/local_date.dart';
import '../../../models/study_availability.dart';
import '../../calendar/providers/availability_providers.dart';
import '../../settings/providers/settings_providers.dart';
import '../domain/planner_input.dart';

/// The planner's view of the stored availability and preferences (SF-015).
///
/// Built only from the same documents the availability screen saves, so the
/// planner always plans with exactly what the student entered: weekly slots
/// per ISO weekday, each override's replacement slots (`null` = keep weekly,
/// `[]` = unavailable) and blocked slots, and session/break/daily-limit
/// minutes from `settings/main` (D-029).
final class PlannerAvailabilityInput {
  const PlannerAvailabilityInput({
    required this.weekly,
    required this.overrides,
    required this.prefs,
  });

  final WeeklyAvailability weekly;
  final Map<LocalDate, DateOverride> overrides;
  final StudyPreferences prefs;
}

/// [WeeklyAvailability] with all seven weekdays of [availability].
WeeklyAvailability toWeeklyAvailability(StudyAvailability availability) =>
    WeeklyAvailability(Map.unmodifiable(availability.days));

/// One [DateOverride] per stored override, keyed by its local date.
Map<LocalDate, DateOverride> toDateOverrides(
  Iterable<AvailabilityOverride> overrides,
) => Map.unmodifiable({
  for (final override in overrides)
    override.localDate: DateOverride(
      availableSlots: override.availableSlots,
      blockedSlots: override.blockedSlots,
    ),
});

/// Overrides inside the planner horizon: today and the next
/// [PlanInput.horizonDays] - 1 days.
final plannerHorizonOverridesProvider =
    StreamProvider<List<AvailabilityOverride>>((ref) {
      final today = ref.watch(calendarTodayProvider);
      return ref
          .watch(availabilityRepositoryProvider)
          .watchOverrides(
            from: today,
            until: today.addDays(PlanInput.horizonDays),
          );
    });

/// Availability and preferences for the next planning run (SF-025 reads it).
final plannerAvailabilityInputProvider =
    FutureProvider<PlannerAvailabilityInput>((ref) async {
      final weekly = await ref.watch(weeklyAvailabilityProvider.future);
      final overrides = await ref.watch(plannerHorizonOverridesProvider.future);
      final settings = await ref.watch(userSettingsProvider.future);
      return PlannerAvailabilityInput(
        weekly: toWeeklyAvailability(weekly),
        overrides: toDateOverrides(overrides),
        prefs: StudyPreferences.fromSettings(settings),
      );
    });
