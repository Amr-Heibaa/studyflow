// SFP-36: S23 against real Auth/Firestore, never against the cloud.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firebase_environment.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/courses/data/firebase_course_repository.dart';
import 'package:studyflow/features/planner/data/planner_firestore_codec.dart';
import 'package:studyflow/features/statistics/domain/study_statistics.dart';
import 'package:studyflow/features/statistics/presentation/screens/statistics_screen.dart';
import 'package:studyflow/features/statistics/providers/statistics_providers.dart';
import 'package:studyflow/features/study_tracking/data/firebase_study_log_repository.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/features/tasks/data/firebase_task_repository.dart';
import 'package:studyflow/models/models.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Real time: the rules accept a log's createdAt only within five minutes
  // of the server (SFP-59, D-053). Nothing here depends on the date.
  final now = DateTime.now().toUtc();
  final run = DateTime.now().microsecondsSinceEpoch;
  late FirebaseEnvironment environment;
  late FirebaseAuthRepository auth;
  late FirebaseFirestore db;
  setUpAll(() async {
    TimeZoneBootstrap.initialize();
    environment = await FirebaseBootstrap.initialize();
    expect(environment.usesEmulator, isTrue, reason: 'Never run against cloud');
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
  });
  tearDown(() => auth.logout());

  Future<void> waitFor(WidgetTester tester, String label) async {
    for (var i = 0; i < 200; i++) {
      if (find.text(label).evaluate().isNotEmpty) return;
      await tester.pump(const Duration(milliseconds: 100));
    }
    fail('Timed out waiting for $label');
  }

  // The task, log and accepted-session queries deliver independent snapshots.
  // A visible minutes total alone does not prove the other queries have
  // caught up with the committed transactions.
  Future<StudyStatistics> waitForStatistics(
    WidgetTester tester,
    ProviderContainer container,
    StatisticsQuery query,
    bool Function(StudyStatistics) matches,
    String description,
  ) async {
    for (var i = 0; i < 200; i++) {
      final state = container.read(studyStatisticsProvider(query));
      if (state is AsyncData<StudyStatistics> && matches(state.value)) {
        return state.value;
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
    final state = container.read(studyStatisticsProvider(query));
    final value = state.value;
    fail(
      'Timed out waiting for $description. '
      'Last state: $state; tasks=${value?.totalTasks}, '
      'completedTasks=${value?.completedTasks}, '
      'minutes=${value?.studiedMinutes}, sessions=${value?.plannedSessions}, '
      'completedSessions=${value?.completedSessions}',
    );
  }

  AcademicTask task(String id, String tag) => AcademicTask(
    id: id,
    courseId: 'course',
    title: 'Task $tag',
    type: AcademicTaskType.assignment,
    deadline: now.add(const Duration(days: 1)),
    priority: AcademicTaskPriority.high,
    estimatedMinutes: 60,
    remainingMinutes: 60,
    status: AcademicTaskStatus.pending,
    source: AcademicTaskSource.manual,
    createdAt: now,
    updatedAt: now,
  );

  Future<String> seed(String tag, int minutes) async {
    final email = 'sfp36-$run-$tag@example.test';
    final uid = (await auth.register(
      fullName: 'Statistics $tag',
      email: email,
      password: 'Password1',
    )).uid;
    final user = db.collection('users').doc(uid);
    await user.update({
      'timeZone': 'Africa/Cairo',
      'onboardingCompleted': true,
    });
    final clock = FixedClock(now);
    final courses = FirebaseCourseRepository(db, clock, uid: uid);
    final tasks = FirebaseTaskRepository(db, clock, uid: uid);
    final logs = FirebaseStudyLogRepository(db, clock, uid: uid);
    for (final id in ['course', 'destination']) {
      await courses.add(
        Course(
          id: id,
          name: '$id $tag',
          difficulty: CourseDifficulty.medium,
          color: '#635BDB',
          isArchived: false,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    await tasks.add(task('task', tag));
    await tasks.add(task('historical-task', tag));
    // Seed the accepted-session fixture; finish it via the real log transaction.
    await user
        .collection('studySessions')
        .doc('session')
        .set(
          encodeNewSession(
            StudySession(
              id: 'session',
              taskId: 'historical-task',
              courseId: 'course',
              startAt: now,
              endAt: now.add(const Duration(minutes: 30)),
              plannedMinutes: 30,
              status: SessionStatus.planned,
              isPinned: false,
              planRevision: 1,
            ),
            now,
          ),
        );
    final historical = StudyLog(
      id: StudyLog.idForSession('session'),
      taskId: 'historical-task',
      courseId: 'course',
      sessionId: 'session',
      studiedAt: now,
      actualMinutes: minutes,
      method: StudyLogMethod.manual,
      createdAt: now,
    );
    expect(
      await logs.recordStudySession(historical),
      StudyLogWriteResult.recorded,
    );
    expect(
      await logs.recordStudySession(historical),
      StudyLogWriteResult.alreadyRecorded,
    );
    await tasks.delete('historical-task');
    final persistedSession = await user
        .collection('studySessions')
        .doc('session')
        .get(const GetOptions(source: Source.server));
    expect(
      persistedSession.data()!['status'],
      SessionStatus.completed.name,
      reason:
          'The real log transaction must complete the accepted session; '
          'deleting its task must preserve session history.',
    );
    return email;
  }

  testWidgets(
    'S23 reads persisted logs and sessions, updates reactively and isolates accounts',
    (tester) async {
      final a = await seed('A', 25);
      final aUid = FirebaseAuth.instance.currentUser!.uid;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            firebaseEnvironmentProvider.overrideWithValue(environment),
            statisticsClockProvider.overrideWithValue(FixedClock(now)),
          ],
          child: const MaterialApp(home: StatisticsScreen()),
        ),
      );
      await waitFor(tester, '25 min');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(StatisticsScreen)),
      );
      final query = (period: StatisticsPeriod.last7Days, courseId: null);
      final initial = await waitForStatistics(
        tester,
        container,
        query,
        (value) =>
            value.studiedMinutes == 25 &&
            value.totalTasks == 1 &&
            value.completedTasks == 0 &&
            value.plannedSessions == 1 &&
            value.completedSessions == 1,
        'initial task, log and completed-session snapshots',
      );
      expect(
        (
          initial.totalTasks,
          initial.completedTasks,
          initial.plannedSessions,
          initial.completedSessions,
        ),
        (1, 0, 1, 1),
      );
      final clock = FixedClock(now);
      final logs = FirebaseStudyLogRepository(db, clock, uid: aUid);
      final tasks = FirebaseTaskRepository(db, clock, uid: aUid);
      final beforeMove = StudyLog(
        id: 'before-move',
        taskId: 'task',
        courseId: 'course',
        studiedAt: now,
        actualMinutes: 15,
        method: StudyLogMethod.manual,
        createdAt: now,
      );
      expect(
        await logs.recordStudySession(beforeMove),
        StudyLogWriteResult.recorded,
      );
      await waitFor(tester, '40 min');
      await tasks.update(task('task', 'A').copyWith(courseId: 'destination'));
      expect(
        await logs.recordStudySession(beforeMove),
        StudyLogWriteResult.alreadyRecorded,
      );
      final afterMove = StudyLog(
        id: 'after-move',
        taskId: 'task',
        courseId: 'destination',
        studiedAt: now,
        actualMinutes: 10,
        method: StudyLogMethod.manual,
        createdAt: now,
      );
      expect(
        await logs.recordStudySession(afterMove),
        StudyLogWriteResult.recorded,
      );
      await waitFor(tester, '50 min');
      final moved = await waitForStatistics(
        tester,
        container,
        query,
        (value) =>
            value.studiedMinutes == 50 &&
            value.byCourse['course']?.studiedMinutes == 40 &&
            value.byCourse['course']?.totalTasks == 0 &&
            value.byCourse['destination']?.studiedMinutes == 10 &&
            value.byCourse['destination']?.totalTasks == 1,
        'historical log attribution and current task course after moving',
      );
      expect(moved.byCourse['course']!.studiedMinutes, 40);
      expect(moved.byCourse['course']!.totalTasks, 0);
      expect(moved.byCourse['destination']!.studiedMinutes, 10);
      expect(moved.byCourse['destination']!.totalTasks, 1);
      final user = db.collection('users').doc(aUid);
      final oldLog = await user
          .collection('studyLogs')
          .doc(beforeMove.id)
          .get(const GetOptions(source: Source.server));
      expect(oldLog.data()!['courseId'], 'course');
      final currentTask = await user
          .collection('tasks')
          .doc('task')
          .get(const GetOptions(source: Source.server));
      expect(currentTask.data()!['remainingMinutes'], 35);
      await auth.logout();
      await seed('B', 55);
      await waitFor(tester, '55 min');
      expect(find.text('50 min'), findsNothing);
      await auth.logout();
      await auth.login(email: a, password: 'Password1');
      await waitFor(tester, '50 min');
      expect(find.text('55 min'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
