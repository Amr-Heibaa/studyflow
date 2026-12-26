/// Everything the planner engine needs to build a plan (SF-005).
///
/// These are planner-side *views* of the shared data. The planner repository
/// (SF-024) builds them from the shared models of SF-003 (tasks/courses),
/// SF-004 (classes/availability/settings), SF-005 (sessions) and
/// SF-006 (study logs). The engine never reads Firestore itself.
///
/// Pure Dart: no Flutter, Firebase or I/O.
library;

import '../../../models/study_session.dart';
import '../../../models/user_settings.dart';
import 'time_slot.dart';

/// Three-step scale shared by student priority (low/medium/high) and course
/// difficulty (easy/medium/hard). Score values come from
/// docs/SCHEDULING_ENGINE.md: 20 / 60 / 100.
enum PlanLevel {
  low(20),
  medium(60),
  high(100);

  const PlanLevel(this.score);

  final int score;
}

/// One active task as the planner sees it.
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

  /// Date and time the task is due (local time).
  final DateTime deadline;

  /// Minutes still to study. Planning never changes this; only study logs do.
  final int remainingMinutes;

  /// The student's priority for this task.
  final PlanLevel priority;

  /// The difficulty of the task's course.
  final PlanLevel difficulty;
}

/// A recurring timetable class (lecture/tutorial/lab). Always blocked.
class ClassSlot {
  const ClassSlot({
    required this.id,
    required this.dayOfWeek,
    required this.time,
  }) : assert(dayOfWeek >= 1 && dayOfWeek <= 7);

  final String id;

  /// ISO day: 1 = Monday … 7 = Sunday.
  final int dayOfWeek;
  final MinuteRange time;
}

/// The student's usual free time for each ISO weekday (1–7).
/// A missing day or an empty list means "not available".
class WeeklyAvailability {
  const WeeklyAvailability(this.days);

  const WeeklyAvailability.none() : days = const {};

  final Map<int, List<MinuteRange>> days;
}

/// A change to availability for one specific date.
class DateOverride {
  const DateOverride({this.availableSlots, this.blockedSlots = const []});

  /// `null` = keep weekly availability; a list (even empty) replaces it.
  /// An empty list means "not available at all that day".
  final List<MinuteRange>? availableSlots;

  /// Busy periods subtracted afterwards.
  final List<MinuteRange> blockedSlots;
}

/// Study minutes already logged, used to respect the daily limit.
class LoggedStudy {
  const LoggedStudy({
    required this.taskId,
    required this.studiedAt,
    required this.actualMinutes,
  }) : assert(actualMinutes > 0);

  final String taskId;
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

  final int sessionMinutes;
  final int breakMinutes;
  final int dailyLimitMinutes;
}

/// The full input of one planning run.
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

  /// Current local time, injected (from a Clock), never read inside the engine.
  final DateTime now;

  /// Student's IANA time zone, e.g. `Africa/Cairo`.
  final String timeZone;

  /// Active tasks only (not completed, deleted or in an archived course).
  final List<PlanTask> tasks;

  final List<ClassSlot> classes;
  final WeeklyAvailability weekly;
  final Map<LocalDate, DateOverride> overrides;

  /// Pinned sessions to keep (if still valid) or report.
  final List<StudySession> pinned;

  /// Already-started, not-ended accepted sessions. Reserve their time and
  /// workload, but never emit them as new proposals or revalidate their past
  /// start. Optional for existing engine callers (D-043).
  final List<StudySession> ongoing;

  /// Study already logged today, counted against the daily limit.
  final List<LoggedStudy> logsToday;

  final StudyPreferences prefs;

  /// Number of calendar days the plan covers, starting today.
  static const int horizonDays = 7;
}
