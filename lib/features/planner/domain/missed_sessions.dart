/// When a study session is missed and what follows from it (D-051). Shared by
/// the planner and the missed-session alerts (SF-030), so they never disagree.
/// Pure Dart: no Flutter or Firebase imports.
library;

import '../../../models/academic_enums.dart';
import '../../../models/academic_task.dart';
import '../../../models/study_session.dart';

/// Whether [session] was planned and its time has passed at [now]. Derived,
/// never written.
bool isSessionMissed(StudySession session, DateTime now) =>
    session.status == SessionStatus.missed ||
    (session.status == SessionStatus.planned && !session.endAt.isAfter(now));

/// Whether missing [session] calls for a new plan: its [task] still has work,
/// and the student has not accepted a plan since it ended.
bool missingNeedsNewPlan(
  StudySession session, {
  required AcademicTask? task,
  required DateTime? lastAcceptedAt,
}) =>
    session.endAt.isAfter(lastAcceptedAt ?? session.startAt) &&
    task != null &&
    task.status != AcademicTaskStatus.completed &&
    task.remainingMinutes > 0;
