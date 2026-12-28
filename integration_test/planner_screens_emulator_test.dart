// SFP-29, SFP-30: the planner screens against the local Auth + Firestore emulators.
//
// The real app and repositories; only the planner clock is controlled, so the
// review time can pass. Synthetic accounts only; never runs against the cloud.
//
//   flutter test integration_test/planner_screens_emulator_test.dart
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firebase_environment.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/services/firestore_date_codec.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/planner/data/planner_firestore_codec.dart';
import 'package:studyflow/features/planner/domain/planner_repository.dart';
import 'package:studyflow/features/planner/presentation/screens/plan_review_screen.dart';
import 'package:studyflow/features/planner/presentation/screens/planner_screen.dart';
import 'package:studyflow/features/planner/presentation/screens/session_details_screen.dart';
import 'package:studyflow/features/planner/providers/planner_providers.dart';
import 'package:studyflow/features/study_tracking/providers/study_tracking_providers.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../test/notifications/fake_local_notifications.dart';

const _password = 'Password1';
const _server = GetOptions(source: Source.server);
final _start = DateTime.utc(2026, 12, 14, 8, 0, 20); // Monday 10:00:20 Cairo
final _created = _start.subtract(const Duration(days: 3));

class _MutableClock implements Clock {
  DateTime value = _start;
  @override
  DateTime now() => value;
}

/// What the planner reads and may write, as the server has it.
typedef _Stored = ({
  Map<String, dynamic> state,
  Map<String, dynamic> task,
  Map<String, Map<String, dynamic>> sessions,
});
typedef _Account = ({String uid, String email, String task});

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final run = DateTime.now().microsecondsSinceEpoch;
  var sequence = 0;
  late FirebaseEnvironment environment;
  late FirebaseFirestore db;
  late FirebaseAuthRepository auth;
  late _MutableClock clock;

  setUpAll(() async {
    TimeZoneBootstrap.initialize();
    environment = await FirebaseBootstrap.initialize();
    expect(environment.usesEmulator, isTrue, reason: 'Never run against cloud');
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
  });
  setUp(() => clock = _MutableClock());
  tearDown(() => auth.logout());

  /// Registers an account with one 130-minute task and stays signed in.
  /// Every day is free 09:00–10:36 and 10:38–18:00.
  /// [sessions] maps an ID to the start of a stored 30-minute session.
  Future<_Account> seed({
    String task = 'Lab report',
    Map<String, DateTime> sessions = const {},
  }) async {
    final email = 'sfp29-$run-${sequence++}@example.test';
    final uid = (await auth.register(
      fullName: 'Planner screens',
      email: email,
      password: _password,
    )).uid;
    final user = db.collection('users').doc(uid);
    final batch = db.batch()
      ..update(user, {'onboardingCompleted': true, 'timeZone': 'Africa/Cairo'})
      ..set(
        user.collection('courses').doc('course'),
        Course(
          id: 'course',
          name: 'Fixture course',
          difficulty: CourseDifficulty.medium,
          color: '#635BDB',
          isArchived: false,
          createdAt: _created,
          updatedAt: _created,
        ).toMap(dateCodec: firestoreDateCodec),
      )
      ..set(
        user.collection('tasks').doc('task'),
        AcademicTask(
          id: 'task',
          courseId: 'course',
          title: task,
          type: AcademicTaskType.assignment,
          deadline: _start.add(const Duration(days: 3)),
          priority: AcademicTaskPriority.high,
          estimatedMinutes: 130,
          remainingMinutes: 130,
          status: AcademicTaskStatus.pending,
          source: AcademicTaskSource.manual,
          createdAt: _created,
          updatedAt: _created,
        ).toMap(dateCodec: firestoreDateCodec),
      )
      ..set(
        user.collection('availability').doc('weekly'),
        StudyAvailability(
          days: {
            for (var d = 1; d <= 7; d++)
              d: [MinuteRange(540, 636), MinuteRange(638, 1080)],
          },
          updatedAt: _created,
        ).toMap(dateCodec: firestoreDateCodec),
      )
      ..update(user.collection('plannerState').doc('current'), {
        'inputRevision': 1,
      });
    await batch.commit();
    final planBatch = db.batch()
      ..update(user.collection('plannerState').doc('current'), {
        'planRevision': 1,
        'generatedFromInputRevision': 1,
        'horizonStart': Timestamp.fromDate(
          _start.subtract(const Duration(hours: 10)),
        ),
        'horizonEnd': Timestamp.fromDate(_start.add(const Duration(days: 7))),
        'lastAcceptedAt': Timestamp.fromDate(_created),
      });
    for (final MapEntry(key: id, value: start) in sessions.entries) {
      planBatch.set(
        user.collection('studySessions').doc(id),
        encodeNewSession(
          StudySession(
            id: id,
            taskId: 'task',
            courseId: 'course',
            startAt: start,
            endAt: start.add(const Duration(minutes: 30)),
            plannedMinutes: 30,
            status: SessionStatus.planned,
            isPinned: false,
            planRevision: 1,
          ),
          _created,
        ),
      );
    }
    await planBatch.commit();
    return (uid: uid, email: email, task: task);
  }

  Future<_Stored> stored(_Account account) async {
    final user = db.collection('users').doc(account.uid);
    final sessions = await user.collection('studySessions').get(_server);
    return (
      state: (await user.collection('plannerState').doc('current').get(_server))
          .data()!,
      task: (await user.collection('tasks').doc('task').get(_server)).data()!,
      sessions: {for (final d in sessions.docs) d.id: d.data()},
    );
  }

  /// Everything the planner may write is exactly as it was.
  Future<void> expectUnchanged(_Account account, _Stored before) async {
    final now = await stored(account);
    expect(now.state, before.state);
    expect(now.task, before.task);
    expect(now.sessions, before.sessions);
  }

  Future<ProviderContainer> openPlanner(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          firebaseEnvironmentProvider.overrideWithValue(environment),
          plannerClockProvider.overrideWithValue(clock),
          calendarClockProvider.overrideWithValue(clock),
          studyTrackingClockProvider.overrideWithValue(clock),
          localNotificationsProvider.overrideWithValue(
            FakeLocalNotifications(),
          ),
        ],
        child: const StudyFlowApp(),
      ),
    );
    await _selectPlanner(tester);
    return ProviderScope.containerOf(
      tester.element(find.byType(PlannerScreen)),
    );
  }

  testWidgets('generate and accept save the plan with the D-045 break', (
    tester,
  ) async {
    final account = await seed(
      sessions: {
        'history': _start.subtract(const Duration(days: 1)),
        'old-future': _start.add(const Duration(hours: 6)),
      },
    );
    final before = await stored(account);
    await openPlanner(tester);
    await _tap(tester, 'plannerGenerate');
    await _waitFor(tester, find.byKey(const Key('planAccept')));
    await expectUnchanged(account, before);

    await _tap(tester, 'planAccept');
    await _waitFor(
      tester,
      find.text('New plan accepted. Your history is kept.'),
    );
    await _waitUntilGone(tester, find.byType(PlanReviewScreen));

    final after = await stored(account);
    expect(after.state['planRevision'], 2);
    expect(after.state['inputRevision'], 1);
    expect(after.task, before.task);
    expect(after.sessions['history'], before.sessions['history']);
    expect(after.sessions.containsKey('old-future'), isFalse);
    final plan = _plan(after.sessions);
    expect(plan.map((s) => s.minutes).reduce((a, b) => a + b), 130);
    // 10:06–10:36, then 10:46: the 2-minute gap at 10:36 is not a full break.
    expect(plan[0].start, DateTime.utc(2026, 12, 14, 8, 6));
    expect(plan[1].start, DateTime.utc(2026, 12, 14, 8, 46));
    for (var i = 1; i < plan.length; i++) {
      expect(
        plan[i].start.difference(plan[i - 1].end).inMinutes,
        greaterThanOrEqualTo(10),
      );
    }
    await _waitFor(tester, find.text(account.task));
  });

  testWidgets(
    'SFP-50 S18 move, retain pin, unpin and accept a rescheduled plan',
    (tester) async {
      final account = await seed(
        sessions: {'manual': DateTime.utc(2026, 12, 14, 14)},
      );
      final before = await stored(account);
      await openPlanner(tester);
      await _waitFor(tester, find.byKey(const Key('plannerSession-manual')));
      await _tap(tester, 'plannerSession-manual');
      await _waitFor(tester, find.byKey(const Key('sessionMove')));
      await _tap(tester, 'sessionMove');
      await _tap(tester, 'moveDay-2026-12-15');
      await _tap(tester, 'moveSave');
      await _waitUntilGone(tester, find.byType(SessionDetailsScreen));
      final moved = await stored(account);
      expect(moved.sessions['manual']!['isPinned'], isTrue);
      expect(
        moved.sessions['manual']!['startAt'],
        Timestamp.fromDate(DateTime.utc(2026, 12, 15, 14)),
      );
      await _tap(tester, 'plannerGenerate');
      await _waitFor(tester, find.byKey(const Key('planAccept')));
      await _tap(tester, 'planAccept');
      await _waitUntilGone(tester, find.byType(PlanReviewScreen));
      final accepted = await stored(account);
      expect(
        accepted.sessions['manual']!['startAt'],
        moved.sessions['manual']!['startAt'],
      );
      expect(accepted.sessions['manual']!['isPinned'], isTrue);

      await _tap(tester, 'plannerDay-2026-12-15');
      await _waitFor(tester, find.byKey(const Key('plannerSession-manual')));
      await _tap(tester, 'plannerSession-manual');
      await _waitFor(tester, find.byKey(const Key('sessionUnpin')));
      expect(find.text('Pinned'), findsOneWidget);
      await _tap(tester, 'sessionUnpin');
      // A snapshot can report the changed pin while the save callback is
      // still in flight. Wait for confirmed commit and the disabled button
      // to disappear; keep checking both the UI and persisted transaction.
      await _waitFor(tester, find.text('Not pinned'));
      await _waitFor(
        tester,
        find.text('Session unpinned. Scheduled time unchanged.'),
      );
      await _waitUntilGone(tester, find.byKey(const Key('sessionUnpin')));
      expect(find.byKey(const Key('sessionUnpin')), findsNothing);
      final unpinned = await stored(account);
      expect(unpinned.sessions, {
        ...accepted.sessions,
        'manual': {...accepted.sessions['manual']!, 'isPinned': false},
      });
      expect(unpinned.state, {
        ...accepted.state,
        'inputRevision': (accepted.state['inputRevision'] as int) + 1,
      });
      expect(unpinned.task, before.task);

      await tester.pageBack();
      await _waitUntilGone(tester, find.byType(SessionDetailsScreen));
      await _tap(tester, 'plannerGenerate');
      await _waitFor(tester, find.byKey(const Key('planAccept')));
      await _tap(tester, 'planAccept');
      await _waitUntilGone(tester, find.byType(PlanReviewScreen));
      final replanned = await stored(account);
      expect(replanned.sessions.containsKey('manual'), isFalse);
      expect(
        replanned.sessions.values.any(
          (session) =>
              session['startAt'] == moved.sessions['manual']!['startAt'],
        ),
        isFalse,
      );
      expect(replanned.task, before.task);
    },
  );

  testWidgets('accepting after the review time saves nothing', (tester) async {
    final account = await seed();
    final before = await stored(account);
    await openPlanner(tester);
    await _tap(tester, 'plannerGenerate');
    await _waitFor(tester, find.byKey(const Key('planAccept')));

    clock.value = _start.add(const Duration(minutes: 6));
    await _tap(tester, 'planAccept');
    await _waitFor(tester, find.textContaining('already passed'));
    await expectUnchanged(account, before);
    await _generateAgainAndAccept(tester);
    expect((await stored(account)).state['planRevision'], 2);
  });

  testWidgets('a session that starts during the review is kept', (
    tester,
  ) async {
    final account = await seed(
      sessions: {'existing': _start.add(const Duration(minutes: 2))},
    );
    final before = await stored(account);
    await openPlanner(tester);
    await _tap(tester, 'plannerGenerate');
    await _waitFor(tester, find.byKey(const Key('planAccept')));

    clock.value = _start.add(const Duration(minutes: 3));
    await _tap(tester, 'planAccept');
    await _waitFor(
      tester,
      find.textContaining('session in your current plan has already started'),
    );
    await expectUnchanged(account, before);

    await _generateAgainAndAccept(tester);
    final after = await stored(account);
    expect(after.state['planRevision'], 2);
    expect(after.sessions['existing'], before.sessions['existing']);
    expect(after.sessions.length, greaterThan(1));
  });

  testWidgets('a plan made before a data change is refused', (tester) async {
    final account = await seed();
    await openPlanner(tester);
    await _tap(tester, 'plannerGenerate');
    await _waitFor(tester, find.byKey(const Key('planAccept')));

    // For example a task edited on another device.
    await db.doc('users/${account.uid}/plannerState/current').update({
      'inputRevision': FieldValue.increment(1),
    });
    final changed = await stored(account);
    await _tap(tester, 'planAccept');
    await _waitFor(tester, find.text('No plan was accepted'));
    await expectUnchanged(account, changed);

    await _generateAgainAndAccept(tester);
    final after = await stored(account);
    expect(after.state['planRevision'], 2);
    expect(after.state['generatedFromInputRevision'], 2);
  });

  testWidgets('Back while accepting waits for the save', (tester) async {
    final account = await seed();
    final container = await openPlanner(tester);
    await _tap(tester, 'plannerGenerate');
    await _waitFor(tester, find.byKey(const Key('planAccept')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('planAccept')));
    await tester.pump();
    expect(container.read(plannerProposalProvider).isLoading, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(container.read(plannerProposalProvider).isLoading, isTrue);
    final review = tester.element(find.byType(PlanReviewScreen));
    expect(ModalRoute.of(review)!.isCurrent, isTrue, reason: 'Back waited');

    await _waitFor(
      tester,
      find.text('New plan accepted. Your history is kept.'),
    );
    await _waitUntilGone(tester, find.byType(PlanReviewScreen));
    expect(find.byType(PlannerScreen), findsOneWidget);
    expect((await stored(account)).state['planRevision'], 2);
  });

  testWidgets('switching account during generate and accept leaks nothing', (
    tester,
  ) async {
    final b = await seed(task: 'Beta task');
    final beforeB = await stored(b);
    await auth.logout();
    final a = await seed(task: 'Alpha task');
    final beforeA = await stored(a);
    final container = await openPlanner(tester);

    Future<void> switchTo(_Account account) async {
      await auth.logout();
      await _waitFor(tester, find.byKey(const Key('loginEmail')));
      await auth.login(email: account.email, password: _password);
      await _selectPlanner(tester);
    }

    for (final accepting in [false, true]) {
      await _tap(tester, 'plannerGenerate');
      if (accepting) {
        await _waitFor(tester, find.byKey(const Key('planAccept')));
        await _tap(tester, 'planAccept');
      }
      expect(container.read(plannerProposalProvider).isLoading, isTrue);
      await switchTo(b);
      // Long enough for a late result of the first account to arrive.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.textContaining(a.task), findsNothing);
      }
      expect(container.read(plannerProposalProvider).value, isNull);
      expect(find.byType(PlanReviewScreen), findsNothing);
      await expectUnchanged(b, beforeB);
      await switchTo(a);
    }

    // The interrupted accept saved the whole plan or nothing.
    final afterA = await stored(a);
    if (afterA.state['planRevision'] == 1) {
      expect(afterA.sessions, beforeA.sessions);
    } else {
      expect(afterA.state['planRevision'], 2);
      expect(
        _plan(afterA.sessions).map((s) => s.minutes).reduce((x, y) => x + y),
        130,
      );
    }
  });

  testWidgets('SFP-30 a new task and a timer log each propose a plan', (
    tester,
  ) async {
    final account = await seed();
    final container = await openPlanner(tester);
    expect(find.text('Generate plan'), findsOneWidget);

    // A scanned task is saved with the same call.
    await container
        .read(taskRepositoryProvider)
        .add(
          AcademicTask(
            id: 'scanned',
            courseId: 'course',
            title: 'Scanned task',
            type: AcademicTaskType.assignment,
            deadline: _start.add(const Duration(days: 4)),
            priority: AcademicTaskPriority.medium,
            estimatedMinutes: 60,
            remainingMinutes: 60,
            status: AcademicTaskStatus.pending,
            source: AcademicTaskSource.ocr,
            createdAt: _created,
            updatedAt: _created,
          ),
        );
    await _waitFor(tester, find.text('Review new plan'));
    PlanProposal proposal() =>
        container.read(plannerProposalProvider).requireValue!;
    expect(
      proposal().result.sessions.map((s) => s.taskId),
      contains('scanned'),
    );
    expect((await stored(account)).sessions, isEmpty);

    // Rejecting keeps the plan and is not proposed again.
    await _tap(tester, 'plannerGenerate');
    await _waitFor(tester, find.byKey(const Key('planReject')));
    await _tap(tester, 'planReject');
    await _waitUntilGone(tester, find.byType(PlanReviewScreen));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(container.read(plannerProposalProvider).value, isNull);
    }
    expect((await stored(account)).state['planRevision'], 1);

    // The planner clock stays at _start; the log carries the real time,
    // since the rules accept createdAt only within five minutes of the
    // server (SFP-59, D-053).
    final finishedAt = DateTime.now().toUtc();
    final log = StudyLog(
      id: 'focus-1',
      taskId: 'task',
      courseId: 'course',
      studiedAt: finishedAt,
      actualMinutes: 50,
      method: StudyLogMethod.timer,
      createdAt: finishedAt,
    );
    final logs = container.read(studyLogRepositoryProvider);
    await logs.recordStudySession(log);
    await logs.recordStudySession(log); // TC-13: the same finish again.
    await _waitFor(tester, find.text('Review new plan'));
    final after = await stored(account);
    expect(after.state['inputRevision'], 3);
    expect(after.task['remainingMinutes'], 80);
    expect(after.sessions, isEmpty);
    expect(proposal().basedOnInputRevision, 3);
  });

  testWidgets('SFP-30 missed and conflicting sessions get a recovery plan', (
    tester,
  ) async {
    final account = await seed(
      sessions: {
        'missed': _start.subtract(const Duration(hours: 1)),
        'next': _start.add(const Duration(hours: 2)),
      },
    );
    final before = await stored(account);
    final container = await openPlanner(tester);
    await _waitFor(tester, find.textContaining('You missed a study session'));
    await _waitFor(tester, find.text('Review new plan'));
    await expectUnchanged(account, before);

    // A class at 12:00-13:00 in Cairo, over the next session.
    await container
        .read(classRepositoryProvider)
        .add(
          TimetableClass(
            id: 'class',
            courseId: 'course',
            type: TimetableClassType.lecture,
            dayOfWeek: DateTime.monday,
            startMinute: 720,
            endMinute: 780,
            createdAt: _created,
            updatedAt: _created,
          ),
        );
    await _waitFor(tester, find.text('Conflict'));
    expect((await stored(account)).sessions, before.sessions);

    await _waitFor(tester, find.text('Review new plan'));
    await _tap(tester, 'plannerGenerate');
    await _waitFor(tester, find.byKey(const Key('planAccept')));
    await _tap(tester, 'planAccept');
    await _waitUntilGone(tester, find.byType(PlanReviewScreen));

    final after = await stored(account);
    expect(after.state['planRevision'], 2);
    expect(after.sessions['missed'], before.sessions['missed']);
    expect(after.sessions.containsKey('next'), isFalse);
    expect(
      _plan(after.sessions).map((s) => s.minutes).reduce((x, y) => x + y),
      130,
    );
    await _waitFor(tester, find.text('Generate plan'));
    expect(find.text('Conflict'), findsNothing);
  });
}

/// Stored sessions of the accepted plan, sorted by start.
List<({DateTime start, DateTime end, int minutes})> _plan(
  Map<String, Map<String, dynamic>> sessions,
) => [
  for (final s in sessions.values)
    if (s['planRevision'] == 2)
      (
        start: (s['startAt'] as Timestamp).toDate().toUtc(),
        end: (s['endAt'] as Timestamp).toDate().toUtc(),
        minutes: s['plannedMinutes'] as int,
      ),
]..sort((a, b) => a.start.compareTo(b.start));

Future<void> _selectPlanner(WidgetTester tester) async {
  final tab = find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text('Planner'),
  );
  await _waitFor(tester, tab);
  await tester.tap(tab);
  await _waitFor(tester, find.byKey(const Key('plannerGenerate')));
  await tester.pumpAndSettle();
}

Future<void> _generateAgainAndAccept(WidgetTester tester) async {
  await tester.tap(find.text('Generate again'));
  await _waitFor(tester, find.byKey(const Key('planAccept')));
  await _tap(tester, 'planAccept');
  await _waitUntilGone(tester, find.byType(PlanReviewScreen));
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _waitFor(WidgetTester tester, Finder finder) =>
    _waitUntil(tester, () => finder.evaluate().isNotEmpty, '$finder');

Future<void> _waitUntilGone(WidgetTester tester, Finder finder) =>
    _waitUntil(tester, () => finder.evaluate().isEmpty, 'no $finder');

Future<void> _waitUntil(
  WidgetTester tester,
  bool Function() done,
  String what,
) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('Timed out waiting for $what');
    await tester.pump(const Duration(milliseconds: 100));
  }
}
