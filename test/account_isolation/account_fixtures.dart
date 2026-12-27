// SFP-48: two synthetic accounts with distinguishable data, and repositories
// whose reads can load, fail, wait or succeed on demand.

import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/data/availability_repository.dart';
import 'package:studyflow/features/calendar/data/class_repository.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/courses/data/course_repository.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/planner/data/firebase_planner_repository.dart';
import 'package:studyflow/features/planner/providers/planner_providers.dart';
import 'package:studyflow/features/profile/data/student_repository.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/features/settings/data/settings_repository.dart';
import 'package:studyflow/features/settings/providers/settings_providers.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/features/study_tracking/providers/study_tracking_providers.dart';
import 'package:studyflow/features/tasks/data/task_repository.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../auth/fake_auth_repository.dart';
import '../models/calendar_fixtures.dart';
import '../models/model_fixtures.dart';
import '../notifications/fake_local_notifications.dart';

const accountA = AuthUser(uid: 'uid-a', email: 'amina.a@example.test');
const accountB = AuthUser(uid: 'uid-b', email: 'basel.b@example.test');
const syntheticPassword = 'Password1';

/// Thursday 2026-12-10.
final isolationNow = DateTime.utc(2026, 12, 10, 10);
final isolationWeek = LocalDate(2026, 12, 7);

/// How one account's repositories answer reads.
enum ReadMode { data, waiting, failing }

/// One account's data. Every value differs between A and B.
final class AccountData {
  AccountData(this.user, {required this.isA});

  final AuthUser user;
  final bool isA;
  ReadMode mode = ReadMode.data;

  /// When set, classes answer with this instead of [mode].
  ReadMode? classesMode;

  /// When set, the planner state answers with this instead of [mode].
  ReadMode? plannerStateMode;

  /// Open reads, to deliver late answers.
  final _open = <MultiStreamController<Object?>, Object? Function()>{};

  /// Holds every write until the test completes it.
  Completer<void>? writeGate;

  /// Every write that reached this account's repositories.
  int writes = 0;

  /// Counts a write, then holds it while [writeGate] is set.
  Future<void> write() async {
    writes++;
    await writeGate?.future;
  }

  /// The stored study session, and when the current plan was accepted.
  SessionStatus sessionStatus = SessionStatus.planned;
  DateTime? lastAcceptedAt;

  /// Sessions of a newly accepted plan, besides the stored one.
  List<StudySession> newSessions = const [];

  /// Changes the stored task, as after an edit.
  AcademicTask Function(AcademicTask task)? taskEdit;

  /// False shows first-time setup.
  bool setupDone = true;

  /// The stored theme.
  ThemePreference theme = ThemePreference.system;

  /// Replaces the stored time zone.
  String? zone;

  /// Moves the stored class to another weekday.
  int? classDay;

  /// The stored reminder settings.
  NotificationPreferences notifications =
      const NotificationPreferences.allEnabled();

  /// A new name for the stored profile, as after an edit.
  String? newName;

  /// Classes written through this account's repository.
  final addedClasses = <TimetableClass>[];

  /// Settings written through this account's repository.
  final savedSettings = <UserSettings>[];

  /// Profiles written through this account's repository.
  final savedProfiles = <StudentProfile>[];

  int get openReads => _open.length;
  String get tag => isA ? 'A' : 'B';

  StudentProfile get profile => StudentProfile(
    uid: user.uid,
    fullName: newName ?? (isA ? 'Amina Alpha' : 'Basel Beta'),
    email: user.email,
    timeZone: zone ?? (isA ? 'Africa/Nairobi' : 'Asia/Tokyo'),
    onboardingCompleted: setupDone,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  Course get course => buildCourse(name: '$tag course');
  AcademicTask get task {
    final stored = buildAcademicTask(id: 'task-$tag');
    return taskEdit?.call(stored) ?? stored;
  }

  /// A session of [task] that takes half an hour.
  StudySession sessionAt(
    DateTime start, {
    required String id,
    SessionStatus status = SessionStatus.planned,
  }) => StudySession(
    id: id,
    taskId: task.id,
    courseId: course.id,
    startAt: start,
    endAt: start.add(const Duration(minutes: 30)),
    plannedMinutes: 30,
    status: status,
    isPinned: false,
    planRevision: 1,
  );
  StudyLog get studyLog => StudyLog(
    id: 'log-$tag',
    taskId: 'task-$tag',
    courseId: task.courseId,
    studiedAt: isolationNow.subtract(const Duration(hours: 1)),
    actualMinutes: isA ? 30 : 45,
    method: StudyLogMethod.manual,
    createdAt: isolationNow,
  );
  TimetableClass get timetableClass => buildTimetableClass(
    id: 'class-$tag',
    dayOfWeek: classDay ?? (isA ? DateTime.monday : DateTime.tuesday),
    location: 'Hall $tag',
  );
  UserSettings get settings => buildUserSettings().copyWith(
    theme: theme,
    notifications: notifications,
    dailyLimitMinutes: isA ? 120 : 180,
  );

  /// Only A has study time, so planning readiness differs too.
  StudyAvailability get weekly => StudyAvailability(
    days: {
      if (isA) DateTime.monday: [MinuteRange(600, 660)],
    },
    updatedAt: updatedAt,
  );
  AvailabilityOverride get dateChange => AvailabilityOverride(
    localDate: LocalDate(2026, 12, 11),
    availableSlots: [if (isA) MinuteRange(480, 540)],
    updatedAt: updatedAt,
  );

  Stream<T> read<T>(T Function() value, {ReadMode? as}) =>
      Stream.multi((controller) {
        _open[controller] = value;
        controller.onCancel = () => _open.remove(controller);
        switch (as ?? mode) {
          case ReadMode.data:
            controller.add(value());
          case ReadMode.waiting:
            break;
          case ReadMode.failing:
            controller.addError(Exception('read failed'));
        }
      });

  /// Answers every open read, however late.
  void deliver() {
    for (final MapEntry(key: controller, value: value) in [..._open.entries]) {
      controller.add(value());
    }
  }
}

final class _Students implements StudentRepository {
  _Students(this.data);
  final AccountData data;
  @override
  Stream<StudentProfile?> watchProfile() =>
      data.read<StudentProfile?>(() => data.profile);
  @override
  Future<void> updateProfile(StudentProfile profile) async {
    data.savedProfiles.add(profile);
    await data.write();
  }
}

final class _Settings implements SettingsRepository {
  _Settings(this.data);
  final AccountData data;
  @override
  Stream<UserSettings> watchSettings() => data.read(() => data.settings);
  @override
  Future<void> updateSettings(UserSettings settings) async {
    data.savedSettings.add(settings);
    await data.write();
  }

  @override
  Future<void> editSettings(
    UserSettings Function(UserSettings current) change,
  ) async {
    final next = change(data.settings);
    data.savedSettings.add(next);
    await data.write();
    data.theme = next.theme;
    data.notifications = next.notifications;
    data.deliver();
  }
}

final class _Classes implements ClassRepository {
  _Classes(this.data);
  final AccountData data;
  @override
  Stream<List<TimetableClass>> watchClasses() =>
      data.read(() => [data.timetableClass], as: data.classesMode);
  @override
  Future<void> add(TimetableClass timetableClass) async {
    data.addedClasses.add(timetableClass);
    await data.write();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Availability implements AvailabilityRepository {
  _Availability(this.data);
  final AccountData data;
  @override
  Future<void> updateWeekly(StudyAvailability availability) => data.write();
  @override
  Stream<StudyAvailability> watchAvailability() => data.read(() => data.weekly);
  @override
  Stream<List<AvailabilityOverride>> watchOverrides({
    required LocalDate from,
    required LocalDate until,
  }) => data.read(() => [data.dateChange]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Courses implements CourseRepository {
  _Courses(this.data);
  final AccountData data;
  @override
  Stream<List<Course>> watchCourses({bool includeArchived = false}) =>
      data.read(
        () => [
          includeArchived
              ? data.course.copyWith(isArchived: true, archivedAt: updatedAt)
              : data.course,
        ],
      );
  @override
  Future<void> add(Course course) => data.write();
  @override
  Future<void> archive(String courseId) => data.write();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Tasks implements TaskRepository {
  _Tasks(this.data);
  final AccountData data;
  @override
  Stream<List<AcademicTask>> watchTasks({bool includeDeleted = false}) =>
      data.read(() => [data.task]);
  @override
  Future<void> complete(String taskId) => data.write();
  @override
  Future<void> add(AcademicTask task) => data.write();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Planner implements PlannerProposalRepository {
  _Planner(this.data);
  final AccountData data;
  @override
  Stream<PlannerState> watchPlannerState() => data.read(
    () => PlannerState(
      inputRevision: data.isA ? 1 : 2,
      planRevision: 0,
      generatedFromInputRevision: 0,
      lastAcceptedAt: data.lastAcceptedAt,
    ),
    as: data.plannerStateMode,
  );
  @override
  Stream<List<StudySession>> watchSessions({
    required DateTime from,
    required DateTime to,
  }) => data.read(
    () => [
      data.sessionAt(
        isolationNow,
        id: 'session-${data.tag}',
        status: data.sessionStatus,
      ),
      ...data.newSessions,
    ],
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Logs implements StudyLogRepository {
  _Logs(this.data);
  final AccountData data;
  @override
  Stream<List<StudyLog>> watchLogs({
    DateTime? from,
    DateTime? until,
    String? taskId,
  }) => data.read(() => [data.studyLog]);
  @override
  Future<StudyLogWriteResult> recordStudySession(StudyLog log) async {
    await data.write();
    return StudyLogWriteResult.recorded;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _PhoneClock implements Clock {
  _PhoneClock(this.accounts);
  final TwoAccounts accounts;
  @override
  DateTime now() => accounts.now;
}

/// Accounts A and B behind one fake sign-in.
final class TwoAccounts {
  TwoAccounts({AuthUser? signedIn})
    : auth = FakeAuthRepository(signedIn: signedIn) {
    for (final user in [accountA, accountB]) {
      auth.addAccount(user.email, syntheticPassword, uid: user.uid);
    }
  }

  final FakeAuthRepository auth;
  final a = AccountData(accountA, isA: true);
  final b = AccountData(accountB, isA: false);

  /// The phone both students use, and its time for calendar and reminders.
  final phone = FakeLocalNotifications();
  DateTime now = isolationNow;

  Future<void> signIn(AccountData account) =>
      auth.login(email: account.user.email, password: syntheticPassword);

  Future<void> signOut() => auth.logout();

  AccountData _of(String? uid) => switch (uid) {
    'uid-a' => a,
    'uid-b' => b,
    _ => throw StateError('No signed-in student.'),
  };

  /// Repositories rebuilt per account, exactly like the production ones.
  late final List<Override> overrides = [
    authRepositoryProvider.overrideWithValue(auth),
    localNotificationsProvider.overrideWithValue(phone),
    calendarClockProvider.overrideWithValue(_PhoneClock(this)),
    courseClockProvider.overrideWithValue(FixedClock(isolationNow)),
    taskClockProvider.overrideWithValue(FixedClock(isolationNow)),
    plannerClockProvider.overrideWithValue(FixedClock(isolationNow)),
    plannerRepositoryProvider.overrideWith(
      (ref) => _Planner(_of(ref.watch(currentUidProvider))),
    ),
    studentRepositoryProvider.overrideWith(
      (ref) => _Students(_of(ref.watch(currentUidProvider))),
    ),
    settingsRepositoryProvider.overrideWith(
      (ref) => _Settings(_of(ref.watch(currentUidProvider))),
    ),
    classRepositoryProvider.overrideWith(
      (ref) => _Classes(_of(ref.watch(currentUidProvider))),
    ),
    availabilityRepositoryProvider.overrideWith(
      (ref) => _Availability(_of(ref.watch(currentUidProvider))),
    ),
    courseRepositoryProvider.overrideWith(
      (ref) => _Courses(_of(ref.watch(currentUidProvider))),
    ),
    studyLogRepositoryProvider.overrideWith(
      (ref) => _Logs(_of(ref.watch(currentUidProvider))),
    ),
    taskRepositoryProvider.overrideWith(
      (ref) => _Tasks(_of(ref.watch(currentUidProvider))),
    ),
  ];
}
