/// Pure timetable rules for recurring classes (SF-014). No Flutter or
/// Firebase imports.
library;

import '../../../models/calendar_enums.dart';
import '../../../models/calendar_validation.dart';
import '../../../models/course.dart';
import '../../../models/local_date.dart';
import '../../../models/timetable_class.dart';

/// Short English weekday names by ISO weekday (1 = Monday … 7 = Sunday).
const isoWeekdayShortNames = <int, String>{
  1: 'Mon',
  2: 'Tue',
  3: 'Wed',
  4: 'Thu',
  5: 'Fri',
  6: 'Sat',
  7: 'Sun',
};

/// "Lecture", "Tutorial", "Lab".
String classTypeLabel(TimetableClassType type) => switch (type) {
  TimetableClassType.lecture => 'Lecture',
  TimetableClassType.tutorial => 'Tutorial',
  TimetableClassType.lab => 'Lab',
};

/// How a course is named on timetable chips and cards: its code, else its
/// name.
String courseLabel(Course course) => course.code ?? course.name;

/// Form rules for S14 (V1.2 prototype).
abstract final class ClassFormRules {
  /// Shortest class the form accepts (prototype rule; the model only needs
  /// end after start).
  static const minMinutes = 30;
  static const maxLocationLength = 100;

  /// Start and end offered for a new class: 10:00–11:30.
  static const defaultStartMinute = 10 * 60;
  static const defaultEndMinute = 11 * 60 + 30;

  static String? duration(int startMinute, int endMinute) {
    if (endMinute <= startMinute) return 'End time must be after start time.';
    if (endMinute - startMinute < minMinutes) {
      return 'Classes must be at least $minMinutes minutes.';
    }
    return null;
  }

  static String? location(String? value) {
    final location = value?.trim() ?? '';
    if (location.length > maxLocationLength) {
      return 'Use at most $maxLocationLength characters.';
    }
    return null;
  }
}

/// Whether two classes share a weekday and their `[start, end)` ranges
/// overlap. Back-to-back classes (one ends when the next starts) do not.
bool classesOverlap(TimetableClass a, TimetableClass b) =>
    a.dayOfWeek == b.dayOfWeek &&
    a.startMinute < b.endMinute &&
    b.startMinute < a.endMinute;

/// The first class in [others] that [candidate] would overlap, or null.
///
/// The candidate itself (same ID) is skipped, so editing a class never
/// conflicts with its old version. When [activeCourseIds] is given, classes
/// of other courses (archived ones) are ignored, as they are hidden from the
/// timetable.
TimetableClass? findClassConflict(
  TimetableClass candidate,
  Iterable<TimetableClass> others, {
  Set<String>? activeCourseIds,
}) {
  final clashes = [
    for (final other in others)
      if (other.id != candidate.id &&
          (activeCourseIds == null ||
              activeCourseIds.contains(other.courseId)) &&
          classesOverlap(candidate, other))
        other,
  ]..sort(compareClasses);
  return clashes.isEmpty ? null : clashes.first;
}

/// Contract order: weekday (from Saturday), start minute, then document ID.
int compareClasses(TimetableClass a, TimetableClass b) {
  final byDay = weekDays
      .indexOf(a.dayOfWeek)
      .compareTo(weekDays.indexOf(b.dayOfWeek));
  if (byDay != 0) return byDay;
  final byStart = a.startMinute.compareTo(b.startMinute);
  return byStart != 0 ? byStart : a.id.compareTo(b.id);
}

/// The recurring classes that happen on [date]: those whose ISO weekday is
/// the date's weekday on the student's local calendar, in time order.
List<TimetableClass> classesOn(
  LocalDate date,
  Iterable<TimetableClass> classes,
) => [
  for (final c in classes)
    if (c.dayOfWeek == date.isoWeekday) c,
]..sort(compareClasses);

/// "Conflicts with CSC422 lecture (every Monday, 10:00–11:30). Pick another
/// time or day."
String describeConflict(
  TimetableClass clash, {
  required String courseName,
  required String dayName,
}) =>
    'Conflicts with $courseName ${classTypeLabel(clash.type).toLowerCase()} '
    '(every $dayName, ${clash.timeRange}). Pick another time or day.';
