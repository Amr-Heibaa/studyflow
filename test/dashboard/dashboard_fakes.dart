import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/data/availability_repository.dart';
import 'package:studyflow/features/calendar/data/class_repository.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/courses/data/course_repository.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/planner/data/firebase_planner_repository.dart';
import 'package:studyflow/features/planner/domain/plan_result.dart';
import 'package:studyflow/features/planner/domain/planner_repository.dart';
import 'package:studyflow/features/planner/providers/planner_providers.dart';
import 'package:studyflow/features/profile/data/student_repository.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/features/settings/data/settings_repository.dart';
import 'package:studyflow/features/settings/providers/settings_providers.dart';
import 'package:studyflow/features/statistics/providers/statistics_providers.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/features/study_tracking/providers/study_tracking_providers.dart';
import 'package:studyflow/features/tasks/data/task_repository.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/calendar_fixtures.dart';
import '../models/model_fixtures.dart';
import '../notifications/fake_local_notifications.dart';

/// Thursday 2026-12-10, 12:00 in Cairo (the fixture profile's zone, UTC+2).
final dashboardNow = DateTime.utc(2026, 12, 10, 10);

class MutableClock implements Clock {
  MutableClock(this.value);
  DateTime value;
  @override
  DateTime now() => value;
}

/// One stored value whose live reads can load, fail or change on demand.
class Source<T> {
  Source(this._value);

  T _value;
  bool failing = false;
  bool waiting = false;
  int reads = 0;
  final _open = <MultiStreamController<T>>{};

  T get value => _value;

  /// Stores [next] and tells every open read, as a Firestore write does.
  set value(T next) {
    _value = next;
    for (final read in [..._open]) {
      read.add(next);
    }
  }

  Stream<T> watch() => Stream.multi((read) {
    reads++;
    _open.add(read);
    read.onCancel = () => _open.remove(read);
    if (failing) {
      read.addError(Exception('read failed'));
    } else if (!waiting) {
      read.add(_value);
    }
  });
}

/// Everything one student has stored. A new account is empty.
class DashboardData {
  final clock = MutableClock(dashboardNow);
  final profile = Source<StudentProfile?>(
    buildStudentProfile().copyWith(fullName: 'Maya Adel'),
  );
  final settings = Source(buildUserSettings());
  final weekly = Source(StudyAvailability(days: {}, updatedAt: updatedAt));
  final overrides = Source(<AvailabilityOverride>[]);
  final classes = Source(<TimetableClass>[]);
  final courses = Source(<Course>[]);
  final tasks = Source(<AcademicTask>[]);
  final logs = Source(<StudyLog>[]);
  final planner = Source(
    const PlannerState(
      inputRevision: 0,
      planRevision: 0,
      generatedFromInputRevision: 0,
    ),
  );
  final sessions = Source(<StudySession>[]);

  List<Source<Object?>> get sources => [
    profile,
    settings,
    weekly,
    overrides,
    classes,
    courses,
    tasks,
    logs,
    planner,
    sessions,
  ];

  /// A student with one course, class, task, session and log, all today.
  void populate() {
    courses.value = [buildCourse()];
    classes.value = [buildTimetableClass(dayOfWeek: DateTime.thursday)];
    tasks.value = [buildAcademicTask()];
    weekly.value = StudyAvailability(
      days: {
        for (var day = 1; day <= 7; day++) day: [MinuteRange(0, 1440)],
      },
      updatedAt: updatedAt,
    );
    planner.value = PlannerState(
      inputRevision: 1,
      planRevision: 1,
      generatedFromInputRevision: 1,
      lastAcceptedAt: dashboardNow.subtract(const Duration(hours: 5)),
    );
    sessions.value = [
      buildSession('done', hours: -2, status: SessionStatus.completed),
      buildSession('next', hours: 1),
      buildSession('later', hours: 3),
    ];
    logs.value = [buildLog('log-1', 90)];
  }

  late final List<Override> overridesList = [
    currentUidProvider.overrideWithValue('student-1'),
    localNotificationsProvider.overrideWithValue(FakeLocalNotifications()),
    studentRepositoryProvider.overrideWithValue(_Students(this)),
    ...dataOverrides,
  ];

  /// Clocks and stored data without the account itself, for tests that sign in
  /// through the auth gate.
  late final List<Override> dataOverrides = [
    calendarClockProvider.overrideWithValue(clock),
    plannerClockProvider.overrideWithValue(clock),
    statisticsClockProvider.overrideWithValue(clock),
    taskClockProvider.overrideWithValue(clock),
    courseClockProvider.overrideWithValue(clock),
    settingsRepositoryProvider.overrideWithValue(_Settings(this)),
    availabilityRepositoryProvider.overrideWithValue(_Availability(this)),
    classRepositoryProvider.overrideWithValue(_Classes(this)),
    courseRepositoryProvider.overrideWithValue(_Courses(this)),
    taskRepositoryProvider.overrideWithValue(_Tasks(this)),
    studyLogRepositoryProvider.overrideWithValue(_Logs(this)),
    plannerRepositoryProvider.overrideWithValue(_Planner(this)),
  ];
}

/// A 50-minute session starting [hours] from [dashboardNow].
StudySession buildSession(
  String id, {
  required int hours,
  SessionStatus status = SessionStatus.planned,
  String taskId = 'task-1',
}) {
  final start = dashboardNow.add(Duration(hours: hours));
  return StudySession(
    id: id,
    taskId: taskId,
    courseId: 'course-1',
    startAt: start,
    endAt: start.add(const Duration(minutes: 50)),
    plannedMinutes: 50,
    status: status,
    isPinned: false,
    planRevision: 1,
  );
}

StudyLog buildLog(String id, int minutes, {DateTime? at}) => StudyLog(
  id: id,
  taskId: 'task-1',
  courseId: 'course-1',
  studiedAt: at ?? dashboardNow.subtract(const Duration(hours: 1)),
  actualMinutes: minutes,
  method: StudyLogMethod.manual,
  createdAt: dashboardNow,
);

/// Only the reads are used; a write is a test mistake.
abstract class _ReadOnly {
  _ReadOnly(this.data);
  final DashboardData data;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Students extends _ReadOnly implements StudentRepository {
  _Students(super.data);
  @override
  Stream<StudentProfile?> watchProfile() => data.profile.watch();
}

class _Settings extends _ReadOnly implements SettingsRepository {
  _Settings(super.data);
  @override
  Stream<UserSettings> watchSettings() => data.settings.watch();
}

class _Availability extends _ReadOnly implements AvailabilityRepository {
  _Availability(super.data);
  @override
  Stream<StudyAvailability> watchAvailability() => data.weekly.watch();
  @override
  Stream<List<AvailabilityOverride>> watchOverrides({
    required LocalDate from,
    required LocalDate until,
  }) => data.overrides.watch();
}

class _Classes extends _ReadOnly implements ClassRepository {
  _Classes(super.data);
  @override
  Stream<List<TimetableClass>> watchClasses() => data.classes.watch();
}

class _Courses extends _ReadOnly implements CourseRepository {
  _Courses(super.data);
  @override
  Stream<List<Course>> watchCourses({bool includeArchived = false}) =>
      data.courses.watch().map(
        (courses) => [
          for (final c in courses)
            if (includeArchived || !c.isArchived) c,
        ],
      );
}

class _Tasks extends _ReadOnly implements TaskRepository {
  _Tasks(super.data);
  @override
  Stream<List<AcademicTask>> watchTasks({bool includeDeleted = false}) =>
      data.tasks.watch().map(
        (tasks) => [
          for (final t in tasks)
            if (includeDeleted || !t.isDeleted) t,
        ],
      );
}

class _Logs extends _ReadOnly implements StudyLogRepository {
  _Logs(super.data);
  @override
  Stream<List<StudyLog>> watchLogs({
    DateTime? from,
    DateTime? until,
    String? taskId,
  }) => data.logs.watch();
}

class _Planner extends _ReadOnly implements PlannerProposalRepository {
  _Planner(super.data);
  @override
  Future<PlanProposal> generateProposal() async => PlanProposal(
    result: const PlanResult(),
    basedOnInputRevision: data.planner.value.inputRevision,
    basedOnPlanRevision: data.planner.value.planRevision,
    generatedAt: data.clock.now(),
  );
  @override
  Stream<PlannerState> watchPlannerState() => data.planner.watch();
  @override
  Stream<List<StudySession>> watchSessions({
    required DateTime from,
    required DateTime to,
  }) => data.sessions.watch().map(
    (sessions) => [
      for (final s in sessions)
        if (!s.startAt.isBefore(from) && s.startAt.isBefore(to)) s,
    ],
  );
}
