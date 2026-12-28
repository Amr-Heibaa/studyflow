// SFP-41 (SF-037): OCR and study-tracking QA on an Android emulator.
//
// The real app, the real image_picker adapter (ImagePickerScanImageSource),
// ML Kit, the parser, S19/S20, S21 and the Firestore repositories against the
// local Firebase Emulator Suite. Only the ImagePicker plugin underneath the
// adapter is replaced: it returns a generated picture in the app cache, as
// the system camera and gallery do, or the platform error the plugin raises.
// The system camera app itself and a physical phone are checked by hand
// (docs/TEST_RESULTS.md). Synthetic accounts only; never the cloud.
//
// Run with Auth + Firestore emulators and an Android emulator connected:
//   flutter test integration_test/sfp41_ocr_tracking_qa_emulator_test.dart

library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/shell_destinations.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firebase_environment.dart';
import 'package:studyflow/core/services/firestore_date_codec.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/courses/data/firebase_course_repository.dart';
import 'package:studyflow/features/scanner/data/scan_image_source.dart';
import 'package:studyflow/features/scanner/providers/scanner_providers.dart';
import 'package:studyflow/features/study_tracking/presentation/screens/focus_timer_screen.dart';
import 'package:studyflow/features/study_tracking/providers/study_tracking_providers.dart';
import 'package:studyflow/features/tasks/domain/task_form_input.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../test/notifications/fake_local_notifications.dart';

const _withDeadline =
    'CS305 Mobile Application Development\n'
    'Assignment 3: Offline Sync\n'
    'Deadline: 20/01/2027 11:59 PM\n'
    'Submit on Moodle.';

const _withoutDeadline =
    'CS305 Mobile Application Development\n'
    'Assignment 4: Push Notifications\n'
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
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
  });

  DocumentReference<Map<String, dynamic>> user(String uid) =>
      db.collection('users').doc(uid);
  Future<List<AcademicTask>> storedTasks(String uid) async => [
    for (final document in (await user(uid).collection('tasks').get()).docs)
      AcademicTask.fromMap(
        id: document.id,
        map: document.data(),
        dateCodec: firestoreDateCodec,
      ),
  ];
  Future<List<StudyLog>> storedLogs(String uid) async => [
    for (final document in (await user(uid).collection('studyLogs').get()).docs)
      StudyLog.fromMap(
        id: document.id,
        map: document.data(),
        dateCodec: firestoreDateCodec,
      ),
  ];

  /// A synthetic student past first-time setup, with one course.
  Future<String> student() async {
    final account = await auth.register(
      fullName: 'Synthetic Student',
      email: 'sfp41-$run-${sequence++}@example.test',
      password: 'Password1',
    );
    await user(account.uid).update({'onboardingCompleted': true});
    final now = DateTime.now().toUtc();
    await FirebaseCourseRepository(
      db,
      const SystemClock(),
      uid: account.uid,
    ).add(
      Course(
        id: 'mobile',
        name: 'Mobile Application Development',
        code: 'CS305',
        difficulty: CourseDifficulty.medium,
        color: '#635BDB',
        isArchived: false,
        createdAt: now,
        updatedAt: now,
      ),
    );
    return account.uid;
  }

  /// The real app, on Tasks, with [picker] under the real image adapter.
  Future<ProviderContainer> openApp(
    WidgetTester tester,
    _FakePicker picker, {
    Clock? studyClock,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          firebaseEnvironmentProvider.overrideWithValue(environment),
          scanImageSourceProvider.overrideWithValue(
            ImagePickerScanImageSource(picker),
          ),
          localNotificationsProvider.overrideWithValue(
            FakeLocalNotifications(),
          ),
          if (studyClock != null)
            studyTrackingClockProvider.overrideWithValue(studyClock),
        ],
        child: const StudyFlowApp(),
      ),
    );
    // A freshly installed app can take a moment before its first screen.
    await _waitFor(tester, find.byType(MaterialApp));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await _waitFor(tester, find.byType(NavigationBar));
    container.read(shellTabProvider.notifier).select(ShellTab.tasks);
    await _waitFor(tester, find.byKey(const Key('scanTaskButton')));
    return container;
  }

  Future<void> scanFromGallery(WidgetTester tester) async {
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
  }

  testWidgets('camera: a cancelled photo writes nothing', (tester) async {
    final uid = await student();
    final picker = _FakePicker(camera: () async => null);
    await openApp(tester, picker);

    await _tap(tester, 'scanTaskButton');
    await _tap(tester, 'scannerCameraButton');
    await tester.pumpAndSettle();

    expect(picker.cameraCalls, 1);
    expect(find.byKey(const Key('scannerProblem')), findsNothing);
    expect(find.byKey(const Key('reviewTitleField')), findsNothing);
    expect(find.byKey(const Key('scannerCameraButton')), findsOneWidget);
    expect(await storedTasks(uid), isEmpty);
    await auth.logout();
  });

  testWidgets('camera: denied access explains and offers the gallery', (
    tester,
  ) async {
    final uid = await student();
    final picker = _FakePicker(
      camera: () async => throw PlatformException(
        code: 'camera_access_denied',
        message: 'The user did not allow camera access.',
      ),
      gallery: () => _cachedPicture(_withDeadline),
    );
    await openApp(tester, picker);

    await _tap(tester, 'scanTaskButton');
    await _tap(tester, 'scannerCameraButton');
    await _waitFor(tester, find.byKey(const Key('scannerProblem')));
    expect(find.text('Camera access is off'), findsOneWidget);
    expect(
      find.textContaining('choose a photo from the gallery'),
      findsOneWidget,
    );

    // The gallery still works after the refusal.
    await scanFromGallery(tester);
    await _waitFor(tester, find.byKey(const Key('reviewTitleField')));
    expect(await storedTasks(uid), isEmpty, reason: 'nothing saved yet');
    await auth.logout();
  });

  testWidgets('camera photo: review, save once, the temporary image is gone', (
    tester,
  ) async {
    final uid = await student();
    late File photo;
    final picker = _FakePicker(
      camera: () async {
        photo = await _cachedPicture(_withDeadline);
        return photo;
      },
    );
    await openApp(tester, picker);

    await _tap(tester, 'scanTaskButton');
    await _tap(tester, 'scannerCameraButton');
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

    final title = tester
        .widget<TextField>(find.byKey(const Key('reviewTitleField')))
        .controller!
        .text;
    expect(title, contains('Offline Sync'), reason: 'read from the photo');
    expect(await storedTasks(uid), isEmpty, reason: 'parsing saves nothing');

    await tester.enterText(
      find.byKey(const Key('reviewTitleField')),
      'Assignment 3: Offline Sync (reviewed)',
    );
    // The notice has no estimate; the student enters one, as in SFP-25.
    await tester.enterText(find.byKey(const Key('reviewEstimateField')), '120');
    // Close the keyboard, as a student does, so the rest of the form shows.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    // Priority is the student's call; it is never read from the text.
    await _tap(tester, 'reviewPriority_medium');
    await _tap(tester, 'reviewConfirmedCheckbox');
    // Two quick taps on Save: one task.
    final save = find.byKey(const Key('reviewSaveButton'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.tap(save, warnIfMissed: false);
    await tester.pump();
    await _waitFor(tester, find.text('Task saved.'));
    await tester.pumpAndSettle();

    final task = (await storedTasks(uid)).single;
    expect(task.title, 'Assignment 3: Offline Sync (reviewed)');
    expect(task.source, AcademicTaskSource.ocr);
    expect(task.courseId, 'mobile');
    // 23:59 in Africa/Cairo, UTC+2 in January.
    expect(task.deadline, DateTime.utc(2027, 1, 20, 21, 59));
    expect(task.estimatedMinutes, 120);
    expect(await photo.exists(), isFalse, reason: 'temporary photo deleted');
    await auth.logout();
  });

  testWidgets('gallery: discarding the review deletes the copy', (
    tester,
  ) async {
    final uid = await student();
    late File copy;
    final picker = _FakePicker(
      gallery: () async {
        copy = await _cachedPicture(_withDeadline);
        return copy;
      },
    );
    await openApp(tester, picker);

    await _tap(tester, 'scanTaskButton');
    await scanFromGallery(tester);
    await _waitFor(tester, find.byKey(const Key('reviewTitleField')));
    await _tap(tester, 'reviewDiscardButton');
    await tester.tap(find.text('Discard').last);
    await tester.pumpAndSettle();

    expect(await storedTasks(uid), isEmpty);
    expect(await copy.exists(), isFalse, reason: 'temporary copy deleted');
    await auth.logout();
  });

  testWidgets('no deadline: nothing is invented and nothing is saved', (
    tester,
  ) async {
    final uid = await student();
    final picker = _FakePicker(gallery: () => _cachedPicture(_withoutDeadline));
    await openApp(tester, picker);

    await _tap(tester, 'scanTaskButton');
    await scanFromGallery(tester);
    await _waitFor(tester, find.byKey(const Key('reviewTitleField')));

    // The deadline hints are one text; no date was made up.
    expect(
      find.textContaining('No deadline date found. Enter it if you know it.'),
      findsOneWidget,
    );
    expect(find.text('Choose date'), findsOneWidget);
    await _tap(tester, 'reviewConfirmedCheckbox');
    final save = find.byKey(const Key('reviewSaveButton'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(await storedTasks(uid), isEmpty, reason: 'a deadline is required');
    expect(find.byKey(const Key('reviewTitleField')), findsOneWidget);
    await auth.logout();
  });

  testWidgets('an unreadable picture explains and saves nothing', (
    tester,
  ) async {
    final uid = await student();
    final picker = _FakePicker(gallery: () => _cachedPicture(''));
    await openApp(tester, picker);

    await _tap(tester, 'scanTaskButton');
    await scanFromGallery(tester);
    await _waitFor(tester, find.byKey(const Key('scannerProblem')));

    expect(find.text("We couldn't read this image"), findsOneWidget);
    expect(find.byKey(const Key('reviewTitleField')), findsNothing);
    expect(await storedTasks(uid), isEmpty);
    await auth.logout();
  });

  testWidgets('timer: pause, background and a double finish log once', (
    tester,
  ) async {
    final uid = await student();
    // Starts three minutes back, so that the log's createdAt stays within the
    // five minutes the rules allow (D-053) after the clock is moved forward.
    final clock = _MutableClock(
      DateTime.now().toUtc().subtract(const Duration(minutes: 3)),
    );
    final container = await openApp(tester, _FakePicker(), studyClock: clock);
    final added = await container
        .read(taskControllerProvider.notifier)
        .add(_input(), taskId: 'timer-task');
    expect(added.isSuccess, isTrue);

    Navigator.of(tester.element(find.byType(NavigationBar))).push(
      MaterialPageRoute<Object?>(
        builder: (_) => const FocusTimerScreen(
          taskId: 'timer-task',
          courseId: 'mobile',
          taskTitle: 'Timer task',
          targetMinutes: 50,
          remainingMinutes: 60,
        ),
      ),
    );
    await _tap(tester, 'focusTimerStartButton');

    // One minute of focus, then two paused minutes that must not count.
    clock.advance(const Duration(minutes: 1));
    await _tap(tester, 'focusTimerPauseButton');
    clock.advance(const Duration(minutes: 2));
    await _tap(tester, 'focusTimerResumeButton');

    // The app goes to the background for a minute and comes back.
    final binding = tester.binding;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    clock.advance(const Duration(minutes: 1));
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();

    // Finish, confirm, and confirm again before the first save lands.
    await _tap(tester, 'focusTimerFinishButton');
    await _waitFor(tester, find.text('End & log'));
    await tester.tap(find.text('End & log'));
    await tester.tap(find.text('End & log'), warnIfMissed: false);
    await tester.pump();
    await _waitFor(tester, find.byKey(const Key('focusTimerCompleteMessage')));

    final logs = await storedLogs(uid);
    expect(logs, hasLength(1), reason: 'one log for one timer run');
    expect(logs.single.method, StudyLogMethod.timer);
    expect(logs.single.actualMinutes, 2, reason: 'paused minutes not counted');
    expect((await storedTasks(uid)).single.remainingMinutes, 58);
    await auth.logout();
  });
}

TaskFormInput _input() => TaskFormInput(
  courseId: 'mobile',
  title: 'Timer task',
  description: '',
  type: AcademicTaskType.assignment,
  deadlineDate: DateTime(2027, 1, 20),
  deadlineHour: 10,
  deadlineMinute: 0,
  timeZoneId: 'Africa/Cairo',
  priority: AcademicTaskPriority.medium,
  estimatedMinutes: '60',
  status: AcademicTaskStatus.pending,
);

/// The image_picker plugin under the real adapter: it hands back a file in
/// the app cache, as the system camera and gallery do, or raises the
/// plugin's platform error.
class _FakePicker extends ImagePicker {
  _FakePicker({this.camera, this.gallery});

  final Future<File?> Function()? camera;
  final Future<File?> Function()? gallery;
  int cameraCalls = 0;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    if (source == ImageSource.camera) cameraCalls++;
    final pick = source == ImageSource.camera ? camera : gallery;
    final file = await pick?.call();
    return file == null ? null : XFile(file.path);
  }

  @override
  Future<LostDataResponse> retrieveLostData() async => LostDataResponse.empty();
}

class _MutableClock implements Clock {
  _MutableClock(this._now);

  DateTime _now;

  void advance(Duration by) => _now = _now.add(by);

  @override
  DateTime now() => _now;
}

var _pictures = 0;

/// Writes [text] as a picture into a fresh folder of the app cache, where
/// image_picker puts camera photos and gallery copies.
Future<File> _cachedPicture(String text) async {
  final id = (_pictures++).toRadixString(16).padLeft(12, '0');
  final file = File(
    '${Directory.systemTemp.parent.path}/cache/'
    '3f2504e0-4f89-41d3-9a0c-$id/notice.png',
  );
  await file.parent.create(recursive: true);
  await file.writeAsBytes(await _renderPng(text));
  return file;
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
