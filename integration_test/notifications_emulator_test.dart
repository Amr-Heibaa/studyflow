// SFP-33, SFP-34 (SF-029, SF-030): reminders on a real Android device, with the real app,
// plugin and repositories against the local Firebase Emulator Suite.
// Synthetic accounts only; never runs against the cloud.
//
// Run with Auth + Firestore emulators and an Android emulator connected:
//   flutter test integration_test/notifications_emulator_test.dart
// Allow notifications when Android asks, or once the app is installed run:
//   adb shell pm grant edu.miu.studyflow android.permission.POST_NOTIFICATIONS
// It waits for Android to deliver a real reminder, so it takes minutes.

library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firebase_environment.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/calendar/data/firebase_availability_repository.dart';
import 'package:studyflow/features/calendar/data/firebase_class_repository.dart';
import 'package:studyflow/features/courses/data/firebase_course_repository.dart';
import 'package:studyflow/features/notifications/domain/reminders.dart';
import 'package:studyflow/features/planner/data/firebase_planner_repository.dart';
import 'package:studyflow/features/settings/data/firebase_settings_repository.dart';
import 'package:studyflow/features/planner/data/planner_firestore_codec.dart';
import 'package:studyflow/features/planner/presentation/screens/plan_review_screen.dart';
import 'package:studyflow/features/tasks/data/firebase_task_repository.dart';
import 'package:studyflow/models/models.dart';

import 'support/emulator_fixture_batch.dart';

const _password = 'Password1';
const _zone = 'Africa/Cairo';
const _clock = SystemClock();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final run = DateTime.now().microsecondsSinceEpoch;
  final phone = PluginLocalNotifications();
  late FirebaseEnvironment environment;
  late FirebaseFirestore db;
  late FirebaseAuthRepository auth;

  setUpAll(() async {
    TimeZoneBootstrap.initialize();
    environment = await FirebaseBootstrap.initialize();
    expect(environment.usesEmulator, isTrue, reason: 'must never hit cloud');
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
    await phone.cancelAll();
  });
  setUp(() => auth.logout());
  tearDown(() => auth.logout());

  const server = GetOptions(source: Source.server);
  Future<Map<String, dynamic>> stored(String uid) async =>
      (await db.doc('users/$uid/settings/main').get(server)).data()!;
  Future<int> revision(String uid) async =>
      (await db.doc('users/$uid/plannerState/current').get(server))
              .data()!['inputRevision']
          as int;
  FirebaseTaskRepository tasksOf(String uid) =>
      FirebaseTaskRepository(db, _clock, uid: uid);
  FirebaseSettingsRepository settingsOf(String uid) =>
      FirebaseSettingsRepository(firestore: db, uid: uid);

  Future<({String uid, String email})> register(String name) async {
    final email = 'sfp33-$run-${name.toLowerCase()}@example.test';
    final uid = (await auth.register(
      fullName: '$name Student',
      email: email,
      password: _password,
    )).uid;
    await db.doc('users/$uid').update({
      'onboardingCompleted': true,
      'timeZone': _zone,
    });
    return (uid: uid, email: email);
  }

  /// A class whose reminder is due in one to two minutes, a task, a quiz and
  /// an accepted plan. With [missed], also a session and tasks whose time has
  /// passed; their alerts are due in about a minute.
  Future<({String uid, String email, DateTime classReminderDue})> seed(
    String name, {
    bool missed = false,
  }) async {
    final student = await register(name);
    final uid = student.uid;
    final now = DateTime.now().toUtc();
    await FirebaseCourseRepository(db, _clock, uid: uid).add(
      Course(
        id: 'course-1',
        name: '$name course',
        difficulty: CourseDifficulty.medium,
        color: '#635BDB',
        isArchived: false,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final start = TimeZoneConverter.utcToLocal(
      now.add(const Duration(minutes: 17)),
      _zone,
    );
    final startMinute = start.hour * 60 + start.minute;
    await FirebaseClassRepository(firestore: db, uid: uid).add(
      TimetableClass(
        id: 'class-1',
        courseId: 'course-1',
        type: TimetableClassType.lecture,
        dayOfWeek: start.weekday,
        startMinute: startMinute,
        endMinute: min(startMinute + 60, 1440),
        location: '$name Hall',
        createdAt: now,
        updatedAt: now,
      ),
    );
    final ended = now.subtract(const Duration(minutes: 14));
    for (final (id, type) in [
      ('task-1', AcademicTaskType.assignment),
      ('quiz-1', AcademicTaskType.quiz),
      if (missed) ('late-1', AcademicTaskType.project),
      if (missed) ('late-2', AcademicTaskType.exam),
      if (missed) ('late-3', AcademicTaskType.assignment),
    ]) {
      await tasksOf(uid).add(
        AcademicTask(
          id: id,
          courseId: 'course-1',
          title: '$name $id',
          type: type,
          deadline: id.startsWith('late')
              ? ended
              : now.add(const Duration(days: 4)),
          priority: AcademicTaskPriority.high,
          estimatedMinutes: 50,
          remainingMinutes: 50,
          status: AcademicTaskStatus.pending,
          source: AcademicTaskSource.manual,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    await FirebaseAvailabilityRepository(
      firestore: db,
      uid: uid,
      clock: _clock,
    ).updateWeekly(
      StudyAvailability(
        days: {
          for (var day = 1; day <= 7; day++) day: [MinuteRange(600, 1200)],
        },
        updatedAt: now,
      ),
    );
    final planner = FirebasePlannerRepository(
      firestore: db,
      uid: uid,
      clock: _clock,
    );
    await planner.acceptPlan(await planner.generateProposal());
    if (missed) {
      // The plan was accepted yesterday and had a session until [ended].
      final fixture = EmulatorFixtureBatch()
        ..update(db.doc('users/$uid/plannerState/current'), {
          'lastAcceptedAt': Timestamp.fromDate(
            now.subtract(const Duration(days: 1)),
          ),
        });
      fixture.set(
        db.doc('users/$uid/studySessions/missed-1'),
        encodeNewSession(
          StudySession(
            id: 'missed-1',
            taskId: 'task-1',
            courseId: 'course-1',
            startAt: ended.subtract(const Duration(minutes: 50)),
            endAt: ended,
            plannedMinutes: 50,
            status: SessionStatus.planned,
            isPinned: false,
            planRevision: 1,
          ),
          now,
        ),
      );
      await fixture.commit();
    }
    await auth.logout();
    final due = now.add(const Duration(minutes: 17 - classReminderMinutes));
    return (
      uid: uid,
      email: student.email,
      classReminderDue: due.copyWith(second: 0, millisecond: 0, microsecond: 0),
    );
  }

  test('lead times pass the rules, need no migration and are no planning '
      'change', () async {
    final uid = (await register('Settings')).uid;
    final repo = settingsOf(uid);
    // As saved before SF-029.
    await db.doc('users/$uid/settings/main').update({
      'notifications': {
        for (final type in NotificationType.values)
          type.name: {'enabled': type != NotificationType.exam},
      },
    });
    final old = (await repo.watchSettings().first).notifications;
    expect(old.leadMinutes(NotificationType.deadline), 1440);
    expect(old.isEnabled(NotificationType.exam), isFalse);

    final before = await stored(uid);
    for (final minutes in NotificationPreferences.leadMinutesChoices) {
      await repo.editSettings(
        (s) =>
            s.copyWith(notifications: s.notifications.withLeadMinutes(minutes)),
      );
      final after = await stored(uid);
      expect(after['notifications'], {
        'deadline': {'enabled': true, 'leadMinutes': minutes},
        'exam': {'enabled': false, 'leadMinutes': minutes},
        'classReminder': {'enabled': true},
        'studySession': {'enabled': true},
        'missedSession': {'enabled': true},
      });
      expect(
        {...after}
          ..remove('notifications')
          ..remove('updatedAt'),
        {...before}
          ..remove('notifications')
          ..remove('updatedAt'),
      );
    }
    expect(await revision(uid), 0);
  });

  // As after a logout whose clean-up was cut off: the alarm is still there.
  test('Android refuses a due reminder of an account that is not signed in, '
      'and shows the current one', () async {
    Future<void> schedule(String owner, int id, int seconds) => phone.schedule(
      owner: owner,
      id: id,
      at: DateTime.now().add(Duration(seconds: seconds)),
      timeZoneId: _zone,
      weekly: false,
      title: 'Reminder of $owner',
      body: 'body',
      payload: '',
    );
    Future<Set<int>> ids(Future<List<KnownNotification>> known) async => {
      for (final notification in await known) notification.id,
    };

    /// One that is due leaves the list, shown or not.
    Future<void> waitUntilDue(Set<int> due) async {
      final end = DateTime.now().add(const Duration(minutes: 5));
      while ((await ids(phone.scheduled())).intersection(due).isNotEmpty) {
        expect(DateTime.now().isBefore(end), isTrue, reason: 'not delivered');
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }

    expect(await phone.requestPermission(), isTrue, reason: 'see the top');
    expect(await phone.allowOnly('a'), isTrue);
    await schedule('a', 1, 5);
    await schedule('a', 2, 5);
    expect(await phone.allowOnly(null), isFalse);
    await expectLater(schedule('a', 3, 5), throwsStateError);
    expect(await phone.allowOnly('b'), isTrue);
    await schedule('b', 4, 10);
    expect(await ids(phone.scheduled()), {1, 2, 4});

    await waitUntilDue({1, 2, 4});
    expect(await ids(phone.shown()), {4});

    // Shown ones go with their account.
    await phone.allowOnly(null);
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(await phone.shown(), isEmpty);

    // The first account comes back.
    expect(await phone.allowOnly('a'), isTrue);
    await schedule('a', 5, 5);
    await waitUntilDue({5});
    expect(await ids(phone.shown()), {5});
    await phone.cancelAll();
  }, timeout: const Timeout(Duration(minutes: 7)));

  testWidgets(
    'Android delivers a reminder; logout and a switch leave nothing of A',
    (tester) async {
      final b = await seed('Beta');
      final a = await seed('Alpha');
      final app = _App(tester, environment);

      Future<List<KnownNotification>> all() async => [
        ...await phone.scheduled(),
        ...await phone.shown(),
      ];
      Future<Set<String>> owners() async => {
        for (final n in await phone.scheduled())
          (jsonDecode(n.payload!) as Map)['uid'] as String,
      };
      Future<Set<String>> scheduledKeys() async => {
        for (final n in await phone.scheduled())
          (jsonDecode(n.payload!) as Map)['key'] as String,
      };
      Future<bool> hasAllTypes() async {
        final keys = await scheduledKeys();
        return [
          'classReminder/class-1',
          'deadline/task-1',
          'exam/quiz-1',
          'studySession/',
        ].every((start) => keys.any((key) => key.startsWith(start)));
      }

      await app.launch();
      await app.login(a.email);
      await app.waitUntil(hasAllTypes, 'all reminders of A');
      expect(await owners(), {a.uid});
      final ids = {for (final n in await phone.scheduled()) n.id};

      await app.waitUntil(
        phone.areAllowed,
        'permission: allow notifications or use adb (see the top of the file)',
        seconds: 90,
      );
      final watch = Stopwatch()..start();
      await app.waitUntil(
        () async => (await phone.shown()).any(
          (n) => n.title == 'Lecture: Alpha course',
        ),
        'Android to deliver the class reminder',
        seconds: 300,
      );
      debugPrint('Delivered after ${watch.elapsed.inSeconds} s of waiting.');

      // A new container and widget tree, as after a process restart.
      await app.launch();
      await app.waitFor(find.byType(NavigationBar));
      await app.waitUntil(hasAllTypes, 'reminders after the restart');
      expect({for (final n in await phone.scheduled()) n.id}, ids);
      expect(await phone.shown(), hasLength(1));

      await settingsOf(a.uid).editSettings(
        (s) => s.copyWith(
          notifications: s.notifications.withType(
            NotificationType.exam,
            enabled: false,
          ),
        ),
      );
      await app.waitUntil(
        () async => !(await scheduledKeys()).contains('exam/quiz-1'),
        'the exam reminder to be cancelled',
      );
      await tasksOf(a.uid).complete('task-1');
      await app.waitUntil(
        () async => !(await scheduledKeys()).contains('deadline/task-1'),
        'the reminder of the completed task to be cancelled',
      );
      expect(await all(), isNotEmpty);

      await app.logout();
      await app.waitUntil(() async => (await all()).isEmpty, 'the clean-up');

      await app.login(b.email);
      await app.waitUntil(hasAllTypes, 'all reminders of B');
      expect(await owners(), {b.uid});
      expect(
        (await all()).where((n) => '${n.title}${n.body}'.contains('Alpha')),
        isEmpty,
      );
      await app.logout();
      await app.waitUntil(() async => (await all()).isEmpty, 'the clean-up');
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );

  testWidgets(
    'Android shows a missed session and overdue tasks once; a tap removes only '
    'its own; the student accepts the new plan and completes a task',
    (tester) async {
      final a = await seed('Gamma', missed: true);
      final app = _App(tester, environment);
      Future<Set<int>> ids(Future<List<KnownNotification>> all) async => {
        for (final n in await all) n.id,
      };
      Future<Map<String, dynamic>> plan() async => {
        for (final doc
            in (await db.collection('users/${a.uid}/studySessions').get(server))
                .docs)
          doc.id: doc.data(),
      };

      final notSetBefore = DateTime.now();
      await app.launch();
      await app.login(a.email);
      // By key: planned sessions that are still ahead have the same title.
      final idOf = <String, int>{};
      final payloadOf = <int, String>{};
      await app.waitUntil(() async {
        for (final n in await phone.scheduled()) {
          idOf[(jsonDecode(n.payload!) as Map)['key'] as String] = n.id;
          payloadOf[n.id] = n.payload!;
        }
        return idOf.containsKey('missedSession/missed-1') &&
            idOf.containsKey('overdue/late-1') &&
            idOf.containsKey('overdue/late-3') &&
            idOf.containsKey('classReminder/class-1');
      }, 'the alerts to be set');
      final missed = idOf['missedSession/missed-1']!;
      final overdue = idOf['overdue/late-1']!;
      final tapped = idOf['overdue/late-3']!;
      final lecture = idOf['classReminder/class-1']!;
      // The exam ended at the same time.
      expect(idOf, isNot(contains('overdue/late-2')));
      final before = await plan();
      // Android may deliver until the end of its window: 75 % of the time
      // between setting a reminder and its due time (D-049). It was set after
      // [notSetBefore], so its window ends before [windowEnd]. The class
      // reminder is the last one due. A fixed limit was too short for a start
      // in the first seconds of a minute (SFP-42).
      final due = a.classReminderDue;
      final windowEnd = due.add(due.difference(notSetBefore) * 0.75);
      final watch = Stopwatch()..start();
      await app.waitUntil(
        () async =>
            (await ids(phone.shown()))
                .containsAll({missed, overdue, tapped, lecture}),
        'Android to deliver the alerts and the class reminder',
        seconds: windowEnd.difference(DateTime.now()).inSeconds + 10,
      );
      debugPrint(
        'Class reminder due $due, window ends before $windowEnd; '
        'all shown after ${watch.elapsed.inSeconds} s, at ${DateTime.now()}.',
      );
      expect(
        {for (final n in await phone.shown()) n.title},
        containsAll(['Missed session: Gamma task-1', 'Overdue: Gamma late-1']),
      );
      Future<Set<int>> alertsIn(Future<List<KnownNotification>> all) async =>
          (await ids(all)).intersection({missed, overdue, tapped});
      expect(await alertsIn(phone.scheduled()), isEmpty);

      // A new run of the app neither repeats nor removes them.
      await app.launch();
      await app.waitFor(find.byType(NavigationBar));
      await app.waitUntil(
        () async => (await phone.scheduled()).isNotEmpty,
        'the other reminders',
      );
      await app.waitUntil(() async => true, 'one more frame');
      expect(await alertsIn(phone.scheduled()), isEmpty);
      expect(await alertsIn(phone.shown()), {missed, overdue, tapped});

      // The plugin reports a tap like this. Android itself removes none.
      Future<void> tap(int id) async {
        final shown = await phone.shown();
        final known = shown.singleWhere((n) => n.id == id);
        final payload = known.payload ?? payloadOf[id];
        ServicesBinding.instance.channelBuffers.push(
          'dexterous.com/flutter/local_notifications',
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('didReceiveNotificationResponse', {
              'notificationId': id,
              'payload': payload,
              'notificationResponseType': 0,
            }),
          ),
          (_) {},
        );
        await app.waitUntil(
          () async => !(await ids(phone.shown())).contains(id),
          'the tapped one to go',
        );
      }

      int? tab() => tester
          .widget<NavigationBar>(find.byType(NavigationBar))
          .selectedIndex;
      await tap(tapped);
      expect(tab(), 2, reason: 'Tasks');
      expect(await ids(phone.shown()), containsAll({missed, overdue, lecture}));
      await tap(lecture);
      expect(await alertsIn(phone.shown()), {missed, overdue});
      await app.waitUntil(
        () async => (await ids(phone.scheduled())).contains(lecture),
        "next week's class reminder",
      );

      // The Planner has a proposal; the accepted plan is still the old one.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Planner'),
        ),
      );
      await app.waitFor(find.textContaining('You missed a study session'));
      await app.waitFor(find.text('Review new plan'));
      expect(await plan(), before);
      expect(await alertsIn(phone.shown()), {missed, overdue});

      await app.tap('plannerGenerate');
      await app.tap('planAccept');
      await app.waitUntil(
        () async => find.byType(PlanReviewScreen).evaluate().isEmpty,
        'the plan to be accepted',
      );
      await app.waitUntil(
        () async => !(await ids(phone.shown())).contains(missed),
        'the alert of the missed session to go',
      );
      expect(await alertsIn(phone.shown()), {overdue});
      expect((await plan())['missed-1'], before['missed-1']);

      await tasksOf(a.uid).complete('late-1');
      await app.waitUntil(
        () async => (await alertsIn(phone.shown())).isEmpty,
        'the alert of the completed task to go',
      );
      await app.logout();
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(minutes: 6)),
  );

  testWidgets(
    'once the app notices a disabled account, Android refuses its reminders '
    'and another student can log in',
    (tester) async {
      final b = await seed('Beta2');
      final a = await seed('Alpha2');
      final app = _App(tester, environment);
      Future<Set<String>> owners() async => {
        for (final n in await phone.scheduled())
          (jsonDecode(n.payload!) as Map)['uid'] as String,
      };

      await app.launch();
      await app.login(a.email);
      await app.waitUntil(
        () async => (await owners()).contains(a.uid),
        'reminders of A',
      );
      expect(await _channels(), hasLength(1));

      await _disable(a.uid, environment);
      // Firebase refreshes the token by itself about once an hour.
      await FirebaseAuth.instance.currentUser!
          .getIdToken(true)
          .then<void>((_) {})
          .catchError((_) {});
      await app.waitFor(find.byKey(const Key('loginEmail')));
      await app.waitUntil(
        () async => (await _channels()).isEmpty,
        'the channel to go',
      );
      await app.waitUntil(
        () async => (await phone.scheduled()).isEmpty,
        'the clean-up',
      );

      await app.login(b.email);
      await app.waitUntil(
        () async => (await owners()).contains(b.uid),
        'reminders of B',
      );
      expect(await owners(), {b.uid});
      expect(await _channels(), hasLength(1));
      await app.logout();
      expect(await _channels(), isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

/// The channels of students that exist on the phone.
Future<List<String>> _channels() async => [
  for (final channel
      in await FlutterLocalNotificationsPlugin()
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()!
              .getNotificationChannels() ??
          const <AndroidNotificationChannel>[])
    if (channel.id.startsWith('reminders')) channel.id,
];

/// As an administrator does in the Firebase console, in the Auth emulator.
Future<void> _disable(String uid, FirebaseEnvironment environment) async {
  expect(environment.usesEmulator, isTrue);
  final project = FirebaseAuth.instance.app.options.projectId;
  final client = HttpClient();
  final request = await client.postUrl(
    Uri.parse(
      'http://${environment.emulatorHost}:'
      '${FirebaseEnvironment.authEmulatorPort}/identitytoolkit.googleapis.com/v1/projects/'
      '$project/accounts:update',
    ),
  );
  request.headers
    ..set('Authorization', 'Bearer owner')
    ..contentType = ContentType.json;
  request.write(jsonEncode({'localId': uid, 'disableUser': true}));
  final response = await request.close();
  expect(response.statusCode, 200);
  client.close();
}

class _App {
  _App(this.tester, this.environment);

  final WidgetTester tester;
  final FirebaseEnvironment environment;

  Future<void> launch() => tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [firebaseEnvironmentProvider.overrideWithValue(environment)],
      child: const StudyFlowApp(),
    ),
  );

  Future<void> login(String email) async {
    await waitFor(find.byKey(const Key('loginEmail')));
    await tester.enterText(find.byKey(const Key('loginEmail')), email);
    await tester.enterText(find.byKey(const Key('loginPassword')), _password);
    await tap('loginSubmit');
    await waitFor(find.byType(NavigationBar));
  }

  Future<void> logout() async {
    await tap('profileButton');
    await tap('openSettings');
    await tap('settingsLogout');
    await waitFor(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await waitFor(find.byKey(const Key('loginEmail')));
  }

  Future<void> tap(String key) async {
    await waitFor(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(Key(key)).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)).hitTestable().last);
    await tester.pump();
  }

  Future<void> waitFor(Finder finder) =>
      waitUntil(() async => finder.evaluate().isNotEmpty, '$finder');

  Future<void> waitUntil(
    Future<bool> Function() done,
    String what, {
    int seconds = 30,
  }) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 200));
      if (await done()) return;
    }
    fail('Timed out waiting for $what');
  }
}
