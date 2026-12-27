// SFP-37: Home (S05) in the real app against the local Auth and Firestore
// emulators. Synthetic accounts only; it never runs against the cloud.
//
// Run with both emulators and an Android emulator connected:
//   flutter test integration_test/dashboard_emulator_test.dart

library;

import 'package:cloud_firestore/cloud_firestore.dart' hide Type;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart' show kDoubleTapSlop;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firebase_environment.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/calendar/presentation/screens/calendar_screen.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:studyflow/features/planner/presentation/screens/plan_review_screen.dart';
import 'package:studyflow/features/planner/presentation/screens/planner_screen.dart';
import 'package:studyflow/features/planner/presentation/screens/session_details_screen.dart';
import 'package:studyflow/features/planner/providers/planner_providers.dart';
import 'package:studyflow/features/statistics/domain/study_statistics.dart';
import 'package:studyflow/features/statistics/presentation/screens/statistics_screen.dart';
import 'package:studyflow/features/statistics/providers/statistics_providers.dart';
import 'package:studyflow/features/study_tracking/providers/study_tracking_providers.dart';
import 'package:studyflow/features/tasks/presentation/screens/add_edit_task_screen.dart';
import 'package:studyflow/features/tasks/presentation/screens/tasks_screen.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../test/notifications/fake_local_notifications.dart';

const _password = 'Password1';
const _zone = 'Africa/Cairo';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final run = DateTime.now().microsecondsSinceEpoch;
  String email(String tag) => 'sfp37-$run-$tag@example.test';

  late FirebaseEnvironment environment;
  late FirebaseFirestore db;
  late FirebaseAuthRepository auth;

  setUpAll(() async {
    TimeZoneBootstrap.initialize();
    environment = await FirebaseBootstrap.initialize();
    expect(environment.usesEmulator, isTrue, reason: 'must never hit cloud');
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
    await auth.logout();
    for (final (tag, name) in [('a', 'Amina Alpha'), ('b', 'Basel Beta')]) {
      final user = await auth.register(
        fullName: name,
        email: email(tag),
        password: _password,
      );
      await db.doc('users/${user.uid}').update({
        'timeZone': _zone,
        'onboardingCompleted': true,
      });
      await auth.logout();
    }
  });
  tearDown(() => auth.logout());

  testWidgets('Home follows real data, opens its screens and never mixes two '
      'students', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          firebaseEnvironmentProvider.overrideWithValue(environment),
          localNotificationsProvider.overrideWithValue(
            FakeLocalNotifications(),
          ),
        ],
        child: const StudyFlowApp(),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(StudyFlowApp)),
    );

    Future<void> waitUntil(bool Function() condition, String what) async {
      for (var i = 0; i < 200; i++) {
        if (condition()) return;
        await tester.pump(const Duration(milliseconds: 100));
      }
      final shown = [
        for (final t in tester.widgetList<Text>(find.byType(Text))) t.data,
      ];
      fail('Timed out waiting for $what. On screen: $shown');
    }

    Future<void> waitFor(Finder finder) =>
        waitUntil(() => finder.evaluate().isNotEmpty, '$finder');
    Finder inSection(String name, String text) => find.descendant(
      of: find.byKey(Key('dashboard$name')),
      matching: find.textContaining(text),
    );
    Future<void> tap(Finder finder) async {
      await waitFor(finder);
      await tester.pumpAndSettle();
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> login(String tag) async {
      await waitFor(find.byKey(const Key('loginEmail')));
      await tester.enterText(find.byKey(const Key('loginEmail')), email(tag));
      await tester.enterText(find.byKey(const Key('loginPassword')), _password);
      await tap(find.byKey(const Key('loginSubmit')));
      await waitFor(find.byType(DashboardScreen));
    }

    Future<void> openAndReturn(String key, Type screen) async {
      await tap(find.byKey(Key(key)));
      await waitFor(find.byType(screen));
      await tester.binding.handlePopRoute(); // Android Back
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget, reason: key);
      expect(find.byType(screen, skipOffstage: true), findsNothing);
    }

    // 1. A new account gets a useful start.
    await login('a');
    await waitFor(find.textContaining(', Amina'));
    await waitFor(inSection('Setup', '0 of 4 done'));
    await waitFor(inSection('Next', 'No study plan yet'));
    await waitFor(inSection('Week', 'No activity yet'));

    // 2. Real repository writes reach Home by themselves.
    final now = DateTime.now().toUtc();
    final local = TimeZoneConverter.utcToLocal(now, _zone);
    await container
        .read(courseRepositoryProvider)
        .add(
          Course(
            id: 'course',
            name: 'Alpha course',
            difficulty: CourseDifficulty.medium,
            color: '#635BDB',
            isArchived: false,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await waitFor(inSection('Setup', '1 of 4 done'));
    await container
        .read(classRepositoryProvider)
        .add(
          TimetableClass(
            id: 'class',
            courseId: 'course',
            type: TimetableClassType.lab,
            dayOfWeek: local.weekday,
            startMinute: 0,
            endMinute: 30,
            location: 'Alpha Hall',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await waitFor(inSection('Classes', 'Alpha Hall'));
    await container
        .read(availabilityRepositoryProvider)
        .updateWeekly(
          StudyAvailability(
            days: {
              for (var day = 1; day <= 7; day++) day: [MinuteRange(30, 1440)],
            },
            updatedAt: now,
          ),
        );
    await waitFor(inSection('Setup', '3 of 4 done'));
    AcademicTask task(String id, Duration due) => AcademicTask(
      id: id,
      courseId: 'course',
      title: 'Alpha $id',
      type: AcademicTaskType.assignment,
      deadline: now.add(due),
      priority: AcademicTaskPriority.high,
      estimatedMinutes: 60,
      remainingMinutes: 60,
      status: AcademicTaskStatus.pending,
      source: AcademicTaskSource.manual,
      createdAt: now,
      updatedAt: now,
    );
    final tasks = container.read(taskRepositoryProvider);
    await tasks.add(task('essay', const Duration(days: 5)));
    await waitFor(inSection('Upcoming', 'Alpha essay'));
    await waitUntil(
      () => find.byKey(const Key('dashboardSetup')).evaluate().isEmpty,
      'the finished setup card to disappear',
    );

    // 3. A deadline passes while Home is open: no write, no reload.
    await tasks.add(
      task(
        'quiz',
        DateTime.now().toUtc().difference(now) + const Duration(seconds: 4),
      ),
    );
    await waitFor(inSection('Upcoming', 'Alpha quiz'));
    await waitFor(inSection('Overdue', 'Alpha quiz'));
    expect(inSection('Upcoming', 'Alpha quiz'), findsNothing);
    await tasks.complete('quiz');
    await waitUntil(
      () => find.byKey(const Key('dashboardOverdue')).evaluate().isEmpty,
      'the completed task to leave the overdue list',
    );

    // 4. Accepting a plan shows its first session; opening it starts nothing.
    final planner = container.read(plannerRepositoryProvider);
    await planner.acceptPlan(await planner.generateProposal());
    await waitFor(inSection('Next', 'Alpha essay'));
    await openAndReturn('dashboardOpenSession', SessionDetailsScreen);
    final user = db.doc('users/${FirebaseAuth.instance.currentUser!.uid}');
    expect((await user.collection('studyLogs').get()).docs, isEmpty);

    // 5. Study time reaches both cards with the totals of S23.
    await container
        .read(studyLogRepositoryProvider)
        .recordStudySession(
          StudyLog(
            id: 'log',
            taskId: 'essay',
            courseId: 'course',
            studiedAt: now,
            actualMinutes: 25,
            method: StudyLogMethod.manual,
            createdAt: now,
          ),
        );
    await waitFor(inSection('Today', '25 min studied'));
    await waitFor(inSection('Week', '25 min studied'));
    await waitFor(inSection('Week', '1 of 2 tasks'));
    final week = container
        .read(
          studyStatisticsProvider((
            period: StatisticsPeriod.last7Days,
            courseId: null,
          )),
        )
        .requireValue;
    expect((week.studiedMinutes, week.completedTasks), (25, 1));
    // The log changed the planning data, so the plan is out of date (D-043).
    await waitFor(find.byKey(const Key('dashboardReplan')));

    // 6. Shortcuts; Android Back returns to Home.
    await openAndReturn('dashboardStatistics', StatisticsScreen);
    await openAndReturn('dashboardAdd', AddEditTaskScreen);
    final sessionsBefore = (await user.collection('studySessions').get()).size;
    await openAndReturn('dashboardPlan', PlannerScreen);
    await openAndReturn('dashboardUpcomingLink', TasksScreen);
    await openAndReturn('dashboardClassesLink', CalendarScreen);
    expect(
      (await user.collection('studySessions').get()).size,
      sessionsBefore,
      reason: 'the Plan shortcut generates nothing',
    );

    // A double tap on Plan whose second tap lands on "Generate plan" (D-054).
    final plan = find.byKey(const Key('dashboardPlan'));
    final generate = find.byKey(const Key('plannerGenerate'));
    // At the top of Home, Plan is just above that button on this emulator.
    Scrollable.of(tester.element(plan)).position.jumpTo(0);
    await tester.pumpAndSettle();
    final first = tester.getCenter(plan);
    await tester.tapAt(first);
    await tester.pump(const Duration(milliseconds: 50));
    // The nearest point of the button, as a finger drifts between two taps.
    final button = tester.getRect(generate).deflate(8);
    final second = Offset(
      first.dx,
      first.dy.clamp(button.top, button.bottom).toDouble(),
    );
    expect((second - first).distance, lessThan(kDoubleTapSlop));
    expect(generate.hitTestable(at: Alignment.topCenter), findsOneWidget);
    await tester.tapAt(second);
    await tester.pumpAndSettle();
    expect(find.byType(PlanReviewScreen), findsNothing);
    // The same tap on its own, once the double-tap time is over, does count.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(second);
    await waitFor(find.byType(PlanReviewScreen));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await waitFor(find.byType(DashboardScreen));
    await tester.pumpAndSettle();

    // 7. Archiving hides the course from the lists; history stays (D-052).
    await container.read(courseRepositoryProvider).archive('course');
    await waitUntil(
      () => find.textContaining('Alpha').evaluate().isEmpty,
      'the archived course to leave every list',
    );
    expect(inSection('Week', '25 min studied'), findsOneWidget);
    await container.read(courseRepositoryProvider).restore('course');
    await waitFor(inSection('Upcoming', 'Alpha essay'));

    // 8. B sees nothing of A in any frame, then A gets everything back.
    final leaks = <String>{};
    void check() {
      for (final text in tester.widgetList<Text>(find.byType(Text))) {
        final shown = text.data ?? '';
        if (RegExp('Alpha|Amina|25 min').hasMatch(shown)) leaks.add(shown);
      }
    }

    await auth.logout();
    await waitFor(find.byKey(const Key('loginEmail')));
    await auth.login(email: email('b'), password: _password);
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      check();
    }
    await waitFor(find.textContaining(', Basel'));
    await waitFor(inSection('Setup', '0 of 4 done'));
    check();
    expect(leaks, isEmpty);

    await auth.logout();
    await waitFor(find.byKey(const Key('loginEmail')));
    await auth.login(email: email('a'), password: _password);
    await waitFor(find.textContaining(', Amina'));
    await waitFor(inSection('Classes', 'Alpha Hall'));
    await waitFor(inSection('Week', '25 min studied'));
    await auth.logout();
    await waitFor(find.byKey(const Key('loginEmail')));
    await tester.pump(const Duration(seconds: 3));
  });
}
