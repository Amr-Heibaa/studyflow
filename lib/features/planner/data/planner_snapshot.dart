import '../../../models/models.dart';
import '../../../core/utils/time_zone_converter.dart';
import '../domain/engine/conflict_validator.dart';
import '../domain/plan_result.dart';
import '../domain/planner_input.dart';
import '../domain/planner_repository.dart';
import '../domain/time_slot.dart';
import 'planner_profile_time.dart';
import 'planner_repository_failure.dart';

/// One server-read view, fenced by both planner revisions. All instants here
/// are UTC; only the engine-facing view uses profile-zone wall-clock fields.
final class PlannerSnapshot {
  const PlannerSnapshot({
    required this.state,
    required this.timeZone,
    required this.readDay,
    required this.tasks,
    required this.courses,
    required this.classes,
    required this.availability,
    required this.overrides,
    required this.settings,
    required this.sessions,
    required this.logs,
  });

  final PlannerState state;
  final String timeZone;
  final LocalDate readDay;
  final List<AcademicTask> tasks;
  final List<Course> courses;
  final List<TimetableClass> classes;
  final StudyAvailability availability;
  final List<AvailabilityOverride> overrides;
  final UserSettings settings;
  final List<StudySession> sessions;
  final List<StudyLog> logs;

  DateTime wall(DateTime instant) => profileWallTime(instant, timeZone);

  List<StudySession> futureSessions(DateTime now) => [
    for (final session in sessions)
      if (session.status == SessionStatus.planned &&
          !session.startAt.isBefore(now))
        session,
  ];

  List<StudySession> ongoingSessions(DateTime now) => [
    for (final session in sessions)
      if (session.status == SessionStatus.planned &&
          session.startAt.isBefore(now) &&
          session.endAt.isAfter(now))
        session,
  ];

  PlanInput inputAt(DateTime now) {
    final localNow = wall(now);
    if (LocalDate.fromDateTime(localNow) != readDay) {
      throw const StaleProposalException(
        'The planning day changed. Refresh the plan.',
      );
    }
    final activeCourses = {
      for (final c in courses)
        if (!c.isArchived) c.id: c,
    };
    final activeTasks = [
      for (final task in tasks)
        if (!task.isDeleted &&
            task.status != AcademicTaskStatus.completed &&
            activeCourses.containsKey(task.courseId))
          PlanTask(
            id: task.id,
            title: task.title,
            courseId: task.courseId,
            deadline: wall(task.deadline),
            remainingMinutes: task.remainingMinutes,
            priority: switch (task.priority) {
              AcademicTaskPriority.low => PlanLevel.low,
              AcademicTaskPriority.medium => PlanLevel.medium,
              AcademicTaskPriority.high => PlanLevel.high,
            },
            difficulty: switch (activeCourses[task.courseId]!.difficulty) {
              CourseDifficulty.easy => PlanLevel.low,
              CourseDifficulty.medium => PlanLevel.medium,
              CourseDifficulty.hard => PlanLevel.high,
            },
          ),
    ]..sort((a, b) => a.id.compareTo(b.id));
    final pins =
        [
          for (final s in futureSessions(now))
            if (s.isPinned && _canProjectPin(s)) _wallSession(s),
        ]..sort((a, b) {
          final order = a.startAt.compareTo(b.startAt);
          return order == 0 ? a.id.compareTo(b.id) : order;
        });
    final ongoing = [
      for (final session in ongoingSessions(now)) _wallSession(session),
    ];
    if (ongoing.any((s) => !s.endAt.isAfter(s.startAt))) {
      throw const PlannerRepositoryFailure(
        'An ongoing session crosses a clock change. Try planning after it ends.',
      );
    }
    return PlanInput(
      now: localNow,
      timeZone: timeZone,
      tasks: activeTasks,
      classes: [
        for (final c in classes)
          if (activeCourses.containsKey(c.courseId))
            ClassSlot(id: c.id, dayOfWeek: c.dayOfWeek, time: c.timeRange),
      ],
      weekly: WeeklyAvailability(availability.days),
      overrides: _planningOverrides(),
      pinned: pins,
      ongoing: ongoing,
      logsToday: [
        for (final log in logs)
          if (LocalDate.fromDateTime(wall(log.studiedAt)) ==
              LocalDate.fromDateTime(localNow))
            LoggedStudy(
              taskId: log.taskId,
              studiedAt: wall(log.studiedAt),
              actualMinutes: log.actualMinutes,
            ),
      ],
      prefs: StudyPreferences.fromSettings(settings),
    );
  }

  /// The stored date changes, plus the time of a clock change as busy time.
  /// Without it one session in that hour makes the whole plan unacceptable.
  Map<LocalDate, DateOverride> _planningOverrides() {
    final result = {
      for (final o in overrides)
        o.localDate: DateOverride(
          availableSlots: o.availableSlots,
          blockedSlots: o.blockedSlots,
        ),
    };
    final changes = clockChangeSlots(readDay, PlanInput.horizonDays, timeZone);
    for (final change in changes) {
      for (
        var date = LocalDate.fromDateTime(change.start);
        date.midnightLike(change.end).isBefore(change.end);
        date = date.addDays(1)
      ) {
        final midnight = date.midnightLike(change.end);
        final start = change.start.difference(midnight).inMinutes;
        final end = change.end.difference(midnight).inMinutes;
        final stored = result[date];
        result[date] = DateOverride(
          availableSlots: stored?.availableSlots,
          blockedSlots: [
            ...?stored?.blockedSlots,
            MinuteRange(start < 0 ? 0 : start, end > 1440 ? 1440 : end),
          ],
        );
      }
    }
    return result;
  }

  StudySession _wallSession(StudySession session) => StudySession(
    id: session.id,
    taskId: session.taskId,
    courseId: session.courseId,
    startAt: wall(session.startAt),
    endAt: wall(session.endAt),
    plannedMinutes: session.plannedMinutes,
    status: session.status,
    isPinned: session.isPinned,
    planRevision: session.planRevision,
  );

  bool _canProjectPin(StudySession session) {
    final projected = _wallSession(session);
    if (!projected.endAt.isAfter(projected.startAt)) return false;
    try {
      final resolved = resolveProfileSlot(
        TimeSlot(projected.startAt, projected.endAt),
        timeZone,
      );
      return resolved.start == session.startAt && resolved.end == session.endAt;
    } on TimeZoneConversionException {
      return false;
    } on FormatException {
      return false;
    }
  }

  List<PlanWarning> unprojectablePinWarnings(DateTime now) => [
    for (final pin in futureSessions(now))
      if (pin.isPinned && !_canProjectPin(pin))
        PlanWarning(
          type: PlanWarningType.invalidPin,
          taskId: pin.taskId,
          sessionId: pin.id,
          message: 'A pinned session cannot be represented unambiguously in the current time zone. Move it, shorten it or remove it.',
        ),
  ];

  /// Validate the entire proposed set together, not individual slots alone.
  /// A kept pin retains its existing document ID. New sessions are assigned
  /// document IDs by the repository only after validation.
  List<StudySession> validateProposal(
    List<ProposedSession> proposed,
    DateTime now,
  ) {
    final input = inputAt(now);
    final future = futureSessions(now);
    final usedPins = <String>{};
    final candidates = <StudySession>[];
    for (var i = 0; i < proposed.length; i++) {
      final p = proposed[i];
      final slot = resolveProfileSlot(p.slot, timeZone);
      final pin = p.isPinned
          ? future
                .where(
                  (s) =>
                      s.isPinned &&
                      s.taskId == p.taskId &&
                      s.courseId == p.courseId &&
                      s.startAt == slot.start &&
                      s.endAt == slot.end &&
                      !usedPins.contains(s.id),
                )
                .firstOrNull
          : null;
      if (p.isPinned && pin == null) {
        throw const StaleProposalException(
          'A pinned session is no longer available. Regenerate the plan.',
        );
      }
      if (pin != null) usedPins.add(pin.id);
      candidates.add(
        StudySession(
          id: pin?.id ?? '',
          taskId: p.taskId,
          courseId: p.courseId,
          startAt: slot.start,
          endAt: slot.end,
          plannedMinutes: slot.end.difference(slot.start).inMinutes,
          status: SessionStatus.planned,
          isPinned: p.isPinned,
          planRevision: state.planRevision + 1,
        ),
      );
    }
    final ongoing = ongoingSessions(now);
    for (var i = 0; i < candidates.length; i++) {
      final candidate = candidates[i];
      // The engine keeps ongoing sessions free, so this one started during
      // the student's review (D-048).
      if (ongoing.any(
        (s) =>
            candidate.startAt.isBefore(s.endAt) &&
            s.startAt.isBefore(candidate.endAt),
      )) {
        throw const StaleProposalException(
          'This plan is no longer valid because a session in your current '
          'plan has already started. Generate the plan again.',
        );
      }
      final reasons = _reasons(input, candidate, now, [
        ...ongoing,
        for (var j = 0; j < candidates.length; j++)
          if (i != j) candidates[j],
      ]);
      if (reasons.isNotEmpty) {
        throw StaleProposalException(
          'Plan is no longer valid. ${reasons.first} Regenerate the plan.',
        );
      }
    }
    return candidates;
  }

  StudySession validateMove(String sessionId, TimeSlot newSlot, DateTime now) {
    final previous = sessions.where((s) => s.id == sessionId).firstOrNull;
    if (previous == null ||
        previous.status != SessionStatus.planned ||
        previous.startAt.isBefore(now)) {
      throw const InvalidMoveException(
        'Only future planned sessions can be moved.',
      );
    }
    final slot = resolveProfileSlot(newSlot, timeZone);
    if (slot.end.difference(slot.start) !=
        Duration(minutes: previous.plannedMinutes)) {
      throw const InvalidMoveException(
        'A move must preserve the session duration.',
      );
    }
    final next = StudySession(
      id: previous.id,
      taskId: previous.taskId,
      courseId: previous.courseId,
      startAt: slot.start,
      endAt: slot.end,
      plannedMinutes: previous.plannedMinutes,
      status: previous.status,
      isPinned: true,
      planRevision: previous.planRevision,
    );
    final reasons = _reasons(inputAt(now), next, now, [
      ...ongoingSessions(now),
      ...futureSessions(now).where((s) => s.id != sessionId),
    ]);
    if (reasons.isNotEmpty) throw InvalidMoveException(reasons.first);
    return next;
  }

  /// Accepted future sessions that no longer fit, by ID, with the reason
  /// (SF-026). Checked in time order against the earlier sessions that still
  /// fit, so only the surplus is flagged. Nothing is written.
  Map<String, String> invalidSessions(DateTime now) {
    final input = inputAt(now);
    final invalid = <String, String>{};
    final fitting = ongoingSessions(now);
    final future = futureSessions(now)
      ..sort((a, b) => a.startAt.compareTo(b.startAt));
    for (final session in future) {
      final reasons = _reasons(input, session, now, fitting);
      if (reasons.isEmpty) {
        fitting.add(session);
      } else {
        invalid[session.id] = reasons.first;
      }
    }
    return invalid;
  }

  List<String> _reasons(
    PlanInput input,
    StudySession session,
    DateTime now,
    List<StudySession> others,
  ) {
    final task = input.tasks
        .where((t) => t.id == session.taskId && t.courseId == session.courseId)
        .firstOrNull;
    if (task == null) return ['Its task is no longer active.'];
    final storedTask = tasks.firstWhere((t) => t.id == task.id);
    // UTC instant checks are essential around DST folds and gaps; the pure
    // validator then checks the student's local calendar constraints.
    if (session.startAt.isBefore(now)) return ['This time has already passed.'];
    if (session.endAt.isAfter(storedTask.deadline)) {
      return ['The session ends after the task deadline.'];
    }
    final projected = _wallSession(session);
    final otherWall = <StudySession>[];
    for (final other in others) {
      if (session.startAt.isBefore(other.endAt) &&
          other.startAt.isBefore(session.endAt)) {
        return ['It overlaps another study session.'];
      }
      final projectedOther = _wallSession(other);
      if (!projectedOther.endAt.isAfter(projectedOther.startAt)) {
        // Never guess which occurrence of a repeated hour was intended.
        throw const PlannerRepositoryFailure(
          'An existing study session crosses a clock change. Review the plan.',
        );
      }
      otherWall.add(projectedOther);
    }
    return validateSession(
      input,
      task: task,
      slot: TimeSlot(projected.startAt, projected.endAt),
      otherSessions: otherWall,
    );
  }
}
