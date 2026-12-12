import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/timetable_class.dart';
import '../../calendar/providers/timetable_providers.dart';
import '../domain/planner_input.dart';

/// The planner's view of the stored timetable (SF-014): one [ClassSlot] per
/// recurring class, on its ISO weekday and local minute range. The planner
/// repository (SF-024) puts these into `PlanInput.classes`.
List<ClassSlot> toClassSlots(Iterable<TimetableClass> classes) => [
  for (final c in classes)
    ClassSlot(id: c.id, dayOfWeek: c.dayOfWeek, time: c.timeRange),
];

/// Class slots for the planner, from the timetable the student sees (classes
/// of archived courses are left out). Updates on every class change.
final plannerClassSlotsProvider =
    Provider.autoDispose<AsyncValue<List<ClassSlot>>>(
      (ref) => ref.watch(visibleClassesProvider).whenData(toClassSlots),
    );
