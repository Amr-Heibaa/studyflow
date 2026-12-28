import 'package:studyflow/models/models.dart';

import 'model_fixtures.dart';

/// Monday 09:00–10:30 lecture of `course-1`.
TimetableClass buildTimetableClass({
  String id = 'class-1',
  int dayOfWeek = DateTime.monday,
  int startMinute = 9 * 60,
  int endMinute = 10 * 60 + 30,
  String? location = 'Hall B12',
}) => TimetableClass(
  id: id,
  courseId: 'course-1',
  type: TimetableClassType.lecture,
  dayOfWeek: dayOfWeek,
  startMinute: startMinute,
  endMinute: endMinute,
  location: location,
  createdAt: createdAt,
  updatedAt: updatedAt,
);

UserSettings buildUserSettings() => UserSettings.defaults(updatedAt: updatedAt);

/// Mon 17:00–21:00, Wed 09:00–12:00 and 16:00–18:00, Sat 10:00–15:00.
StudyAvailability buildWeeklyAvailability() => StudyAvailability(
  days: {
    DateTime.monday: [MinuteRange(1020, 1260)],
    DateTime.wednesday: [MinuteRange(960, 1080), MinuteRange(540, 720)],
    DateTime.saturday: [MinuteRange(600, 900)],
  },
  updatedAt: updatedAt,
);

/// Thu 2026-12-10: only 08:00–10:00 free, with 09:00–09:30 blocked.
AvailabilityOverride buildReplacingOverride() => AvailabilityOverride(
  localDate: LocalDate(2026, 12, 10),
  availableSlots: [MinuteRange(480, 600)],
  blockedSlots: [MinuteRange(540, 570)],
  updatedAt: updatedAt,
);
