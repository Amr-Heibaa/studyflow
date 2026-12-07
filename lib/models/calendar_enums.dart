/// Kind of a recurring timetable class (`classes/{classId}.type`).
enum TimetableClassType { lecture, tutorial, lab }

/// Stored theme choice (`settings/main.theme`).
///
/// Pure Dart counterpart of Flutter's `ThemeMode`; the settings feature
/// (SF-023) maps it to `themeModeProvider`.
enum ThemePreference { light, dark, system }

/// Reminder kinds the student can switch on or off
/// (`settings/main.notifications`, US-27 and US-29).
enum NotificationType {
  deadline,
  exam,
  classReminder,
  studySession,
  missedSession,
}
