// SFP-25 (SF-021): a scanned announcement becomes one task.
//
// The real app, ML Kit, parser, S20 and Firestore repositories against the
// local Firebase Emulator Suite. Only the system gallery is replaced, by a
// synthetic image in the app cache. Synthetic accounts only.
//
// Run with Auth + Firestore emulators and an Android emulator connected:
//   flutter test integration_test/scan_task_emulator_test.dart

library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/shell_destinations.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firebase_environment.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/services/firestore_date_codec.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/domain/calendar_events.dart';
import 'package:studyflow/features/calendar/providers/calendar_providers.dart';
import 'package:studyflow/features/courses/data/firebase_course_repository.dart';
import 'package:studyflow/features/scanner/data/scan_image_source.dart';
import 'package:studyflow/features/scanner/providers/scanner_providers.dart';
import 'package:studyflow/features/scanner/providers/task_review_providers.dart';
import 'package:studyflow/features/study_tracking/data/firebase_study_log_repository.dart';
import 'package:studyflow/features/tasks/data/firebase_task_repository.dart';
import 'package:studyflow/features/tasks/data/task_repository.dart';
import 'package:studyflow/features/tasks/data/task_repository_failure.dart';
import 'package:studyflow/features/tasks/domain/task_form_input.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../test/notifications/fake_local_notifications.dart';

const _announcement =
    'CS305 Mobile Application Development\n'
    'Assignment 2: Firebase Login Screen\n'
    'Deadline: 15/01/2027 11:59 PM\n'
    'Submit on Moodle.';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseEnvironment environment;
  late FirebaseFirestore db;
  late FirebaseAuthRepository auth;
  final run = DateTime.now().microsecondsSinceEpoch;
  var sequence = 0;

  setUpAll(() async {
    TimeZoneBootstrap.initialize();
    environment = await FirebaseBootstrap.initialize();
    expect(environment.usesEmulator, isTrue, reason: 'must never hit cloud');
  });
  setUp(() {
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
  });

  /// A separate client. No test signs out, because the shared repository
  /// streams still listen for a while after they are cancelled and would fail
  /// with permission-denied.
  Future<({FirebaseAuthRepository auth, FirebaseFirestore db})> newClient(
    String name,
  ) async {
    final app = await Firebase.initializeApp(
      name: name,
      options: Firebase.app().options,
    );
    final clientAuth = FirebaseAuth.instanceFor(app: app);
    // Named test clients must use the same resolved host as the default app.
    // Physical Android devices reach localhost through adb reverse.
    await clientAuth.useAuthEmulator(
      environment.emulatorHost,
      FirebaseEnvironment.authEmulatorPort,
      automaticHostMapping: false,
    );
    final clientDb = FirebaseFirestore.instanceFor(app: app)
      ..useFirestoreEmulator(
        environment.emulatorHost,
        FirebaseEnvironment.firestoreEmulatorPort,
        automaticHostMapping: false,
      );
    return (
      auth: FirebaseAuthRepository(auth: clientAuth, firestore: clientDb),
      db: clientDb,
    );
  }

  DocumentReference<Map<String, dynamic>> user(String uid) =>
      db.collection('users').doc(uid);
  Future<int> revision(String uid) async =>
      (await user(uid).collection('plannerState').doc('current').get())
              .data()!['inputRevision']
          as int;
  Future<List<AcademicTask>> storedTasks(String uid) async => [
    for (final document in (await user(uid).collection('tasks').get()).docs)
      AcademicTask.fromMap(
        id: document.id,
        map: document.data(),
        dateCodec: firestoreDateCodec,
      ),
  ];

  /// A synthetic student past first-time setup, with two courses.
  Future<String> student() async {
    final account = await auth.register(
      fullName: 'Synthetic Student',
      email: 'sfp25-$run-${sequence++}@example.test',
      password: 'Password1',
    );
    await user(account.uid).update({'onboardingCompleted': true});
    final courses = FirebaseCourseRepository(
      db,
      const SystemClock(),
      uid: account.uid,
    );
    final now = DateTime.now().toUtc();
    for (final (id, code, name) in [
      ('mobile', 'CS305', 'Mobile Application Development'),
      ('databases', 'CS210', 'Databases'),
    ]) {
      await courses.add(
        Course(
          id: id,
          name: name,
          code: code,
          difficulty: CourseDifficulty.medium,
          color: '#635BDB',
          isArchived: false,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    return account.uid;
  }

  test('a retry after a lost answer keeps one task', () async {
    (:auth, :db) = await newClient('lost-answer');
    final uid = await student();
    final before = await revision(uid);
    final repository = _LostAnswerRepository(
      FirebaseTaskRepository(db, const SystemClock(), uid: uid),
    );
    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue(uid),
        taskRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    container.listen(taskReviewControllerProvider, (_, _) {});
    final controller = container.read(taskReviewControllerProvider.notifier);

    // The write lands, but its answer is lost.
    expect(await controller.save(_input(title: 'Quiz 1')), isFalse);
    expect(await storedTasks(uid), hasLength(1));
    // The student edits the draft and tries again, twice.
    final retries = await Future.wait([
      controller.save(_input(title: 'Quiz 1, edited')),
      controller.save(_input(title: 'Quiz 1, edited')),
    ]);
    expect(retries, [true, false]);
    expect(await controller.save(_input(title: 'Again')), isFalse);

    final task = (await storedTasks(uid)).single;
    expect(task.title, 'Quiz 1, edited');
    expect(task.source, AcademicTaskSource.ocr);
    expect(task.remainingMinutes, 60);
    expect(await revision(uid), before + 2, reason: 'one add and one edit');
  });

  test('a retry keeps progress and changes made elsewhere', () async {
    (:auth, :db) = await newClient('changed-elsewhere');
    final uid = await student();
    final before = await revision(uid);
    final direct = FirebaseTaskRepository(db, const SystemClock(), uid: uid);
    final repository = _LostAnswerRepository(direct, lostUpdates: 1);
    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue(uid),
        taskRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    container.listen(taskReviewControllerProvider, (_, _) {});
    final controller = container.read(taskReviewControllerProvider.notifier);
    expect(await controller.save(_input(title: 'Quiz 1')), isFalse);

    // Another device starts the task and raises its priority; a study log
    // takes 20 minutes.
    final landed = (await storedTasks(uid)).single;
    await direct.update(
      landed.copyWith(
        status: AcademicTaskStatus.inProgress,
        priority: AcademicTaskPriority.high,
      ),
    );
    final recordedAt = DateTime.now().toUtc();
    await FirebaseStudyLogRepository(
      db,
      const SystemClock(),
      uid: uid,
    ).recordStudySession(
      StudyLog(
        id: 'scan-retry-log',
        taskId: landed.id,
        courseId: landed.courseId,
        studiedAt: recordedAt,
        actualMinutes: 20,
        method: StudyLogMethod.manual,
        createdAt: recordedAt,
      ),
    );
    expect(await revision(uid), before + 3);
    // S20 keeps the tasks up to date while it is open.
    AcademicTask? seen() => container.read(taskByIdProvider(landed.id));
    for (var i = 0; i < 100 && seen()?.remainingMinutes != 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(seen()?.remainingMinutes, 40);

    // The edit lands, its answer is lost, and the next retry finds it.
    expect(await controller.save(_input(title: 'Quiz 1, edited')), isFalse);
    expect(await revision(uid), before + 4);
    expect(await controller.save(_input(title: 'Quiz 1, edited')), isTrue);
    expect(await revision(uid), before + 4, reason: 'nothing left to write');

    final task = (await storedTasks(uid)).single;
    expect(task.id, landed.id);
    expect(task.title, 'Quiz 1, edited');
    expect(task.status, AcademicTaskStatus.inProgress);
    expect(task.priority, AcademicTaskPriority.high);
    expect(task.remainingMinutes, 40);
    expect(task.createdAt, landed.createdAt);
    expect(task.source, AcademicTaskSource.ocr);
  });

  testWidgets('scan, correct, confirm: one ocr task in Tasks and Calendar', (
    tester,
  ) async {
    final uid = await student();
    final before = await revision(uid);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          firebaseEnvironmentProvider.overrideWithValue(environment),
          scanImageSourceProvider.overrideWithValue(_SyntheticGallery()),
          localNotificationsProvider.overrideWithValue(
            FakeLocalNotifications(),
          ),
        ],
        child: const StudyFlowApp(),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await _waitFor(tester, find.byType(NavigationBar));
    container.read(shellTabProvider.notifier).select(ShellTab.tasks);
    await _waitFor(tester, find.byKey(const Key('scanTaskButton')));

    Future<void> scan() async {
      await _tap(tester, 'scannerGalleryButton');
      await _waitFor(
        tester,
        find.byWidgetPredicate(
          (widget) =>
              widget.key == const Key('scannerScanButton') &&
              (widget as ButtonStyleButton).enabled,
        ),
      );
      await _tap(tester, 'scannerScanButton');
      await _waitFor(tester, find.byKey(const Key('reviewTitleField')));
    }

    // Cancelling writes nothing.
    await _tap(tester, 'scanTaskButton');
    await scan();
    await _tap(tester, 'reviewDiscardButton');
    await tester.tap(find.text('Discard').last);
    await tester.pumpAndSettle();
    expect(await storedTasks(uid), isEmpty);
    expect(await revision(uid), before);

    // Scan again, correct the title and confirm.
    await scan();
    expect(await storedTasks(uid), isEmpty, reason: 'parsing saves nothing');
    await tester.enterText(
      find.byKey(const Key('reviewTitleField')),
      'Assignment 2: Login (reviewed)',
    );
    await tester.enterText(find.byKey(const Key('reviewEstimateField')), '150');
    await _tap(tester, 'reviewPriority_high');
    await _tap(tester, 'reviewConfirmedCheckbox');
    await _tap(tester, 'reviewSaveButton');
    await _waitFor(tester, find.text('Task saved.'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reviewTitleField')), findsNothing);
    expect(find.text('Assignment 2: Login (reviewed)'), findsOneWidget);

    final task = (await storedTasks(uid)).single;
    expect(task.source, AcademicTaskSource.ocr);
    expect(task.title, 'Assignment 2: Login (reviewed)');
    expect(task.courseId, 'mobile');
    expect(task.type, AcademicTaskType.assignment);
    // 23:59 in Africa/Cairo, UTC+2 in January.
    expect(task.deadline, DateTime.utc(2027, 1, 15, 21, 59));
    expect(task.description, 'Submit on Moodle.');
    expect(task.priority, AcademicTaskPriority.high);
    expect(task.estimatedMinutes, 150);
    expect(task.remainingMinutes, 150);
    expect(task.status, AcademicTaskStatus.pending);
    expect(task.completedAt, isNull);
    expect(await revision(uid), before + 1);
    final raw = (await user(
      uid,
    ).collection('tasks').doc(task.id).get()).data()!;
    expect(raw.keys.toSet(), task.toMap().keys.toSet(), reason: 'no extras');

    // Calendar input.
    final week = calendarWeekProvider(LocalDate(2027, 1, 11));
    final subscription = container.listen(week, (_, _) {});
    for (var i = 0; i < 100 && !container.read(week).hasValue; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final friday = container
        .read(week)
        .requireValue
        .singleWhere((day) => day.date == LocalDate(2027, 1, 15));
    final event = friday.events.singleWhere(
      (event) => event.kind == CalendarEventKind.deadline,
    );
    expect(event.task!.id, task.id);
    expect(event.course!.id, 'mobile');
    subscription.close();

    // A manual task still works next to it, through the same repository.
    final manual = await container
        .read(taskControllerProvider.notifier)
        .add(_input(title: 'Manual quiz'), taskId: 'manual-1');
    expect(manual.isSuccess, isTrue);
    await _waitFor(tester, find.text('Manual quiz'));
    expect(
      {for (final task in await storedTasks(uid)) task.title: task.source},
      {
        'Assignment 2: Login (reviewed)': AcademicTaskSource.ocr,
        'Manual quiz': AcademicTaskSource.manual,
      },
    );
    expect(await revision(uid), before + 2);
    // Another student neither sees nor can read it. A second client keeps this
    // one signed in, because the app is still listening to its data.
    final (auth: otherAuth, db: otherDb) = await newClient('other-student');
    final other = await otherAuth.register(
      fullName: 'Other Student',
      email: 'sfp25-$run-other@example.test',
      password: 'Password1',
    );
    final otherUser = otherDb.collection('users').doc(other.uid);
    expect((await otherUser.collection('tasks').get()).docs, isEmpty);
    await expectLater(
      otherDb.doc('users/$uid/tasks/${task.id}').get(),
      throwsA(
        isA<FirebaseException>().having(
          (error) => error.code,
          'code',
          'permission-denied',
        ),
      ),
    );
  });
}

TaskFormInput _input({required String title}) => TaskFormInput(
  courseId: 'databases',
  title: title,
  description: '',
  type: AcademicTaskType.quiz,
  deadlineDate: DateTime(2027, 1, 14),
  deadlineHour: 10,
  deadlineMinute: 0,
  timeZoneId: 'Africa/Cairo',
  priority: AcademicTaskPriority.medium,
  estimatedMinutes: '60',
  status: AcademicTaskStatus.pending,
);

/// Stores the first task, and the first [lostUpdates] edits, but reports a lost
/// connection.
class _LostAnswerRepository implements TaskRepository {
  _LostAnswerRepository(this._inner, {this.lostUpdates = 0});

  final TaskRepository _inner;
  int lostUpdates;
  bool _lost = false;

  @override
  Future<void> add(AcademicTask task) async {
    await _inner.add(task);
    if (_lost) return;
    _lost = true;
    throw const TaskRepositoryFailure(TaskRepositoryError.unavailable);
  }

  @override
  Future<void> update(AcademicTask task) async {
    await _inner.update(task);
    if (lostUpdates == 0) return;
    lostUpdates--;
    throw const TaskRepositoryFailure(TaskRepositoryError.unavailable);
  }

  @override
  Future<void> complete(String taskId) => _inner.complete(taskId);

  @override
  Future<void> delete(String taskId) => _inner.delete(taskId);

  @override
  Stream<List<AcademicTask>> watchTasks({bool includeDeleted = false}) =>
      _inner.watchTasks(includeDeleted: includeDeleted);
}

/// Copies a synthetic announcement into the cache, as `image_picker` does.
class _SyntheticGallery implements ScanImageSource {
  @override
  Future<String?> pick(ScanImageOrigin origin) async {
    final file = File(
      '${Directory.systemTemp.parent.path}/cache/'
      '3f2504e0-4f89-41d3-9a0c-0305e82c3325/notice.png',
    );
    await file.parent.create(recursive: true);
    await file.writeAsBytes(await _renderPng(_announcement));
    return file.path;
  }

  @override
  Future<String?> recoverLost() async => null;
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await _waitFor(tester, finder);
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 200; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Timed out waiting for $finder');
}

Future<Uint8List> _renderPng(String text) async {
  const width = 1400.0;
  const height = 700.0;
  const bounds = ui.Rect.fromLTWH(0, 0, width, height);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, bounds)
    ..drawRect(bounds, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
  final paragraph =
      (ui.ParagraphBuilder(ui.ParagraphStyle(fontSize: 56, height: 1.6))
            ..pushStyle(ui.TextStyle(color: const ui.Color(0xFF000000)))
            ..addText(text))
          .build()
        ..layout(const ui.ParagraphConstraints(width: width - 80));
  canvas.drawParagraph(paragraph, const ui.Offset(40, 60));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width.toInt(), height.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}
