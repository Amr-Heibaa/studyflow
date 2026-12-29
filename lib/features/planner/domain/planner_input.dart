/// The data the planner engine needs.
library;

import '../../../models/study_session.dart';
import '../../../models/user_settings.dart';
import 'time_slot.dart';

/// Level of priority or difficulty, with its score.
enum PlanLevel {
  low(20),
  medium(60),
  high(100);

  const PlanLevel(this.score);

  /// The number used in the task score.
  final int score;
}

/// A task to plan.
class PlanTask {
  const PlanTask({
    required this.id,
    required this.courseId,
    required this.title,
    required this.deadline,
    required this.remainingMinutes,
    required this.priority,
    required this.difficulty,
  }) : assert(remainingMinutes >= 0);

  final String id;
  final String courseId;
  final String title;

  /// The last time to finish the task.
  final DateTime deadline;

  /// Minutes still to study.
  final int remainingMinutes;

  /// How important the task is.
  final PlanLevel priority;

  /// How hard the course is.
  final PlanLevel difficulty;
}

/// A weekly class.
class ClassSlot {
  const ClassSlot({
    required this.id,
    required this.dayOfWeek,
    required this.time,
  }) : assert(dayOfWeek >= 1 && dayOfWeek <= 7);

  final String id;

  /// 1 = Monday, 7 = Sunday.
  final int dayOfWeek;

  /// Start and end of the class.
  final MinuteRange time;
}

/// The student's free time each week.
class WeeklyAvailability {
  const WeeklyAvailability(this.days);

  /// No free time.
  const WeeklyAvailability.none() : days = const {};

  /// Day number (1 = Monday) and the free times of that day.
  final Map<int, List<MinuteRange>> days;
}

/// A change for one date.
class DateOverride {
  const DateOverride({this.availableSlots, this.blockedSlots = const []});

  /// Null keeps the weekly time.
  final List<MinuteRange>? availableSlots;

  /// Busy times on this date.
  final List<MinuteRange> blockedSlots;
}

/// Study time already logged.
class LoggedStudy {
  const LoggedStudy({
    required this.taskId,
    required this.studiedAt,
    required this.actualMinutes,
  }) : assert(actualMinutes > 0);

  final String taskId;

  /// When and how long the student studied.
  final DateTime studiedAt;
  final int actualMinutes;
}

/// The student's planning preferences: a read-only view of the shared
/// [UserSettings] (D-029). It is never stored on its own; build it with
/// [StudyPreferences.fromSettings]. Defaults match [UserSettings.defaults].
class StudyPreferences {
  const StudyPreferences({
    this.sessionMinutes = UserSettings.defaultSessionMinutes,
    this.breakMinutes = UserSettings.defaultBreakMinutes,
    this.dailyLimitMinutes = UserSettings.defaultDailyLimitMinutes,
  }) : assert(sessionMinutes > 0),
       assert(breakMinutes >= 0),
       assert(dailyLimitMinutes > 0);

  /// The planner view of [settings] (`users/{uid}/settings/main`).
  factory StudyPreferences.fromSettings(UserSettings settings) =>
      StudyPreferences(
        sessionMinutes: settings.sessionMinutes,
        breakMinutes: settings.breakMinutes,
        dailyLimitMinutes: settings.dailyLimitMinutes,
      );

  /// Session length, break and most minutes per day.
  final int sessionMinutes;
  final int breakMinutes;
  final int dailyLimitMinutes;
}

/// All the data for one plan.
class PlanInput {
  const PlanInput({
    required this.now,
    required this.timeZone,
    required this.tasks,
    this.classes = const [],
    this.weekly = const WeeklyAvailability.none(),
    this.overrides = const {},
    this.pinned = const [],
    this.ongoing = const [],
    this.logsToday = const [],
    this.prefs = const StudyPreferences(),
  });

  /// The time now for the student.
  final DateTime now;

  final String timeZone;

  /// The tasks to plan.
  final List<PlanTask> tasks;

  /// Classes, weekly free time and changes for some dates.
  final List<ClassSlot> classes;
  final WeeklyAvailability weekly;
  final Map<LocalDate, DateOverride> overrides;

  /// Sessions with a time the student chose.
  final List<StudySession> pinned;

  /// Already-started, not-ended accepted sessions. Reserve their time and
  /// workload, but never emit them as new proposals or revalidate their past
  /// start. Optional for existing engine callers (D-043).
  final List<StudySession> ongoing;

  /// What the student studied today.
  final List<LoggedStudy> logsToday;

  /// Session length, break and daily limit.
  final StudyPreferences prefs;

  /// The plan covers 7 days.
  static const int horizonDays = 7;
}
