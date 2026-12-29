// Course details tests with the Firebase emulators.
//
//   flutter test integration_test/course_details_emulator_test.dart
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
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/courses/presentation/screens/course_details_screen.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/features/study_tracking/providers/study_tracking_providers.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

const _password = 'Password1';

/// Read from the server, not from the phone.
const _server = GetOptions(source: Source.server);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now().toUtc();
  final run = now.microsecondsSinceEpoch;
  late FirebaseEnvironment environment;
  late FirebaseFirestore db;
  late FirebaseAuthRepository auth;

  // Connect to the emulators once.
  setUpAll(() async {
    TimeZoneBootstrap.initialize();
    environment = await FirebaseBootstrap.initialize();
    expect(environment.usesEmulator, isTrue, reason: 'Never run against cloud');
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
  });
  tearDown(() => auth.logout());

  /// Makes a test task.
  AcademicTask task(String id) => AcademicTask(
    id: id,
    courseId: 'course',
    title: 'Task $id',
    type: AcademicTaskType.assignment,
    deadline: now.add(const Duration(days: 2)),
    priority: AcademicTaskPriority.high,
    estimatedMinutes: 120,
    remainingMinutes: 120,
    status: AcademicTaskStatus.pending,
    source: AcademicTaskSource.manual,
    createdAt: now,
    updatedAt: now,
  );

  /// Makes a study log.
  StudyLog log(String id, String taskId, int minutes) => StudyLog(
    id: id,
    taskId: taskId,
    courseId: 'course',
    studiedAt: now,
    actualMinutes: minutes,
    method: StudyLogMethod.manual,
    createdAt: now,
  );

  /// Creates an account and signs in.
  Future<String> register(String name) async {
    final email = 'sfp35-$run-$name@example.test';
    final uid = (await auth.register(
      fullName: 'Student $name',
      email: email,
      password: _password,
    )).uid;
    await db.doc('users/$uid').update({
      'onboardingCompleted': true,
      'timeZone': 'Africa/Cairo',
    });
    return email;
  }

  /// The saved data of the student and the course.
  Future<List<Map<String, dynamic>?>> stored() async {
    final user = db.doc('users/${FirebaseAuth.instance.currentUser!.uid}');
    return [
      (await user.get(_server)).data(),
      (await user.collection('courses').doc('course').get(_server)).data(),
    ];
  }

  /// Opens the app and waits for the tabs.
  Future<ProviderContainer> openApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [firebaseEnvironmentProvider.overrideWithValue(environment)],
        child: const StudyFlowApp(),
      ),
    );
    await _waitFor(tester, find.byType(NavigationBar));
    return ProviderScope.containerOf(tester.element(find.byType(StudyFlowApp)));
  }

  /// Saves a course.
  Future<void> addCourse(ProviderContainer app, String name) => app
      .read(courseRepositoryProvider)
      .add(
        Course(
          id: 'course',
          name: name,
          difficulty: CourseDifficulty.medium,
          color: '#635BDB',
          isArchived: false,
          createdAt: now,
          updatedAt: now,
        ),
      );

  testWidgets(
    'progress follows Firestore and adds nothing to the course or student',
    (tester) async {
      await register('progress');
      final app = await openApp(tester);
      final tasks = app.read(taskRepositoryProvider);
      final logs = app.read(studyLogRepositoryProvider);
      await addCourse(app, 'Databases');
      final before = await stored();
      await _openCourse(tester, 'Databases');

      await _waitFor(tester, find.text('No tasks yet'));
      expect(find.textContaining('%'), findsNothing);
      expect(find.text('0 min'), findsOneWidget);

      await tasks.add(task('one'));
      await tasks.add(task('two'));
      await _waitFor(tester, find.text('0 of 2 tasks completed'));
      expect(find.text('0%'), findsOneWidget);

      final first = log('log-1', 'one', 25);
      expect(
        await logs.recordStudySession(first),
        StudyLogWriteResult.recorded,
      );
      expect(
        await logs.recordStudySession(first),
        StudyLogWriteResult.alreadyRecorded,
      );
      await logs.recordStudySession(log('log-2', 'two', 10));
      await _waitFor(tester, find.text('35 min'));

      await tasks.complete('two');
      await _waitFor(tester, find.text('50%'));

      // The deleted task is not counted.
      await tasks.delete('one');
      await _waitFor(tester, find.text('100%'));
      expect(find.text('1 of 1 tasks completed'), findsOneWidget);
      expect(find.text('35 min'), findsOneWidget);

      expect(await stored(), before);
    },
  );

  testWidgets('an archived course keeps its history', (tester) async {
    await register('archive');
    final app = await openApp(tester);
    await addCourse(app, 'Databases');
    await app.read(taskRepositoryProvider).add(task('one'));
    await app.read(taskRepositoryProvider).add(task('two'));
    await app
        .read(studyLogRepositoryProvider)
        .recordStudySession(log('log-1', 'one', 45));
    await app.read(taskRepositoryProvider).complete('one');
    await app
        .read(classRepositoryProvider)
        .add(
          TimetableClass(
            id: 'class',
            courseId: 'course',
            type: TimetableClassType.lecture,
            dayOfWeek: DateTime.monday,
            startMinute: 600,
            endMinute: 660,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await _openCourse(tester, 'Databases');
    await _waitFor(tester, find.text('50%'));
    expect(find.byTooltip('Edit course'), findsOneWidget);

    await app.read(courseRepositoryProvider).archive('course');
    await _waitFor(tester, find.textContaining('This course is archived'));
    expect(find.byTooltip('Edit course'), findsNothing);
    expect(find.byKey(const Key('courseAddTask')), findsNothing);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('45 min'), findsOneWidget);
    expect(find.text('Monday · Lecture'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Task two'), 200);
    expect(find.text('Task one'), findsOneWidget);
  });

  testWidgets('switching account shows only the next student\'s course', (
    tester,
  ) async {
    // Both students use the same IDs.
    final emails = <String>[];
    for (final (name, minutes) in [('Alpha', 25), ('Beta', 40)]) {
      emails.add(await register(name));
      final app = await openApp(tester);
      await addCourse(app, '$name course');
      await app.read(taskRepositoryProvider).add(task('one'));
      await app
          .read(studyLogRepositoryProvider)
          .recordStudySession(log('log-1', 'one', minutes));
      if (name == 'Beta') {
        await app.read(taskRepositoryProvider).complete('one');
      }
      await auth.logout();
      await tester.pump(const Duration(seconds: 1));
    }

    await auth.login(email: emails[0], password: _password);
    await openApp(tester);
    await _openCourse(tester, 'Alpha course');
    await _waitFor(tester, find.text('25 min'));
    expect(find.text('0%'), findsOneWidget);

    await auth.logout();
    await _waitUntil(
      tester,
      () => find.byType(CourseDetailsScreen).evaluate().isEmpty,
      'course details closed at sign-out',
    );
    void nothingOfAlpha() {
      expect(find.textContaining('Alpha'), findsNothing);
      expect(find.text('25 min'), findsNothing);
    }

    await auth.login(email: emails[1], password: _password);
    await _waitFor(
      tester,
      find.byType(NavigationBar),
      eachFrame: nothingOfAlpha,
    );
    await _openCourse(tester, 'Beta course', eachFrame: nothingOfAlpha);
    await _waitFor(tester, find.text('40 min'), eachFrame: nothingOfAlpha);
    expect(find.text('100%'), findsOneWidget);
  });
}

/// Opens a course from the Courses tab.
Future<void> _openCourse(
  WidgetTester tester,
  String name, {
  void Function()? eachFrame,
}) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Courses'),
    ),
  );
  await _waitFor(tester, find.text(name), eachFrame: eachFrame);
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await _waitFor(
    tester,
    find.byType(CourseDetailsScreen),
    eachFrame: eachFrame,
  );
  await tester.pumpAndSettle();
}

/// Waits until the widget is on the screen.
Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  void Function()? eachFrame,
}) => _waitUntil(tester, () {
  eachFrame?.call();
  return finder.evaluate().isNotEmpty;
}, '$finder');

/// Waits up to 20 seconds.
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
