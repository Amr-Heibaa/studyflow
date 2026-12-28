// SFP-48: one student's data never reaches the next student on the device.
//
// The real app, sign-in form, repositories and ML Kit against the local
// Firebase Emulator Suite. Only the system gallery is replaced. Synthetic
// accounts only; never runs against the cloud.
//
// Run with Auth + Firestore emulators and an Android emulator connected:
//   flutter test integration_test/account_switch_emulator_test.dart

library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/shell_destinations.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firebase_environment.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/data/firebase_availability_repository.dart';
import 'package:studyflow/features/calendar/data/firebase_class_repository.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/calendar/providers/calendar_providers.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/courses/data/firebase_course_repository.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/planner/presentation/planner_availability_input.dart';
import 'package:studyflow/features/profile/data/firebase_student_repository.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/features/scanner/data/scan_image_source.dart';
import 'package:studyflow/features/scanner/providers/scanner_providers.dart';
import 'package:studyflow/features/settings/data/firebase_settings_repository.dart';
import 'package:studyflow/features/settings/providers/settings_providers.dart';
import 'package:studyflow/features/tasks/data/firebase_task_repository.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../test/notifications/fake_local_notifications.dart';

const _password = 'Password1';

/// A synthetic student whose every stored value names them.
class _Student {
  _Student(this.name, this.fullName, this.zone, this.minute, int run)
    : email = 'sfp48-$run-${name.toLowerCase()}@example.test';

  final String name;
  final String fullName;
  final String email;
  final String zone;

  /// Used as start of the weekly slot and date change, and as daily limit.
  final int minute;
  late final String uid;

  /// Text that must never be seen while somebody else is signed in.
  List<String> get marks => [
    fullName,
    email,
    zone,
    '$name course',
    '$name task',
    '$name Hall',
    '#$minute',
  ];
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final run = DateTime.now().microsecondsSinceEpoch;
  final a = _Student('Alpha', 'Amina Alpha', 'Africa/Nairobi', 480, run);
  final b = _Student('Beta', 'Basel Beta', 'Asia/Tokyo', 600, run);
  late FirebaseEnvironment environment;
  late FirebaseFirestore db;
  late FirebaseAuthRepository auth;

  Future<void> seed(_Student student) async {
    student.uid = (await auth.register(
      fullName: student.fullName,
      email: student.email,
      password: _password,
    )).uid;
    final uid = student.uid;
    final now = DateTime.now().toUtc();
    // Keep this override upcoming in the student's zone, even when the
    // device and profile are on different dates or midnight passes mid-test.
    // Two days ahead also falls within the observed seven-day calendar window.
    final overrideDate = LocalDate.fromDateTime(
      TimeZoneConverter.utcToLocal(now, student.zone),
    ).addDays(2);
    final slot = MinuteRange(student.minute, student.minute + 60);

    final profiles = FirebaseStudentRepository(firestore: db, uid: uid);
    final profile = (await profiles.watchProfile().firstWhere(
      (profile) => profile != null,
    ))!;
    await profiles.updateProfile(profile.copyWith(timeZone: student.zone));
    await db.doc('users/$uid').update({'onboardingCompleted': true});

    final settings = FirebaseSettingsRepository(firestore: db, uid: uid);
    await settings.updateSettings(
      (await settings.watchSettings().first).copyWith(
        dailyLimitMinutes: student.minute,
      ),
    );
    final availability = FirebaseAvailabilityRepository(
      firestore: db,
      uid: uid,
      clock: const SystemClock(),
    );
    await availability.updateWeekly(
      StudyAvailability(
        days: {
          DateTime.monday: [slot],
        },
        updatedAt: now,
      ),
    );
    await availability.saveOverride(
      AvailabilityOverride(
        localDate: overrideDate,
        availableSlots: [slot],
        updatedAt: now,
      ),
    );
    final courses = FirebaseCourseRepository(db, const SystemClock(), uid: uid);
    for (final id in ['course-1', 'course-2']) {
      await courses.add(
        Course(
          id: id,
          name: '${student.name} course $id',
          difficulty: CourseDifficulty.medium,
          color: '#635BDB',
          isArchived: false,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    await courses.archive('course-2');
    await FirebaseClassRepository(firestore: db, uid: uid).add(
      TimetableClass(
        id: 'class-1',
        courseId: 'course-1',
        type: TimetableClassType.lecture,
        dayOfWeek: DateTime.monday,
        startMinute: student.minute,
        endMinute: student.minute + 60,
        location: '${student.name} Hall',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await FirebaseTaskRepository(db, const SystemClock(), uid: uid).add(
      AcademicTask(
        id: 'task-1',
        courseId: 'course-1',
        title: '${student.name} task',
        type: AcademicTaskType.assignment,
        deadline: now.add(const Duration(days: 3)),
        priority: AcademicTaskPriority.high,
        estimatedMinutes: 60,
        remainingMinutes: 60,
        status: AcademicTaskStatus.pending,
        source: AcademicTaskSource.manual,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await auth.logout();
  }

  setUpAll(() async {
    TimeZoneBootstrap.initialize();
    environment = await FirebaseBootstrap.initialize();
    expect(environment.usesEmulator, isTrue, reason: 'must never hit cloud');
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
    await auth.logout();
    await seed(a);
    await seed(b);
  });
  tearDown(() => auth.logout());

  testWidgets('A, B, then A again: each student sees only their own data', (
    tester,
  ) async {
    final app = await _App.start(tester, environment, [a, b]);
    for (final student in [a, b, a]) {
      await app.login(student);
      await app.waitForOwnData(student);

      if (student == b) {
        for (final path in [
          'users/${a.uid}',
          'users/${a.uid}/settings/main',
          'users/${a.uid}/availability/weekly',
          'users/${a.uid}/classes/class-1',
          'users/${a.uid}/courses/course-1',
          'users/${a.uid}/tasks/task-1',
        ]) {
          await expectLater(
            db.doc(path).get(const GetOptions(source: Source.server)),
            throwsA(
              isA<FirebaseException>().having(
                (error) => error.code,
                'code',
                'permission-denied',
              ),
            ),
            reason: path,
          );
        }
      }

      await _tap(app, 'profileButton');
      await _waitFor(app, find.byKey(const Key('profileHeaderName')));
      expect(find.text(student.fullName), findsWidgets);
      expect(find.textContaining(student.email), findsWidgets);
      await _tap(app, 'editProfile');
      await _waitFor(app, find.byKey(const Key('profileTimeZone')));
      expect(find.text(student.zone), findsOneWidget);
      await _tap(app, 'cancelProfile');

      await _tap(app, 'profileLogout');
      await _waitFor(app, find.text('Log out?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log out').last);
      await app.waitForSignedOut();
    }
    expect(app.leaks, isEmpty);
  });

  testWidgets('a session that ends on the scan review leaves no draft', (
    tester,
  ) async {
    final app = await _App.start(tester, environment, [a, b]);
    const draftTitle = 'Unsaved scan by Alpha';

    await app.login(a);
    await app.waitForOwnData(a);
    app.container.read(shellTabProvider.notifier).select(ShellTab.tasks);
    await _tap(app, 'scanTaskButton');
    await _tap(app, 'scannerGalleryButton');
    await _waitFor(
      app,
      find.byWidgetPredicate(
        (widget) =>
            widget.key == const Key('scannerScanButton') &&
            (widget as ButtonStyleButton).enabled,
      ),
    );
    await _tap(app, 'scannerScanButton');
    await _waitFor(app, find.byKey(const Key('reviewTitleField')));
    await tester.enterText(
      find.byKey(const Key('reviewTitleField')),
      draftTitle,
    );
    await tester.pump();
    expect(find.text(draftTitle), findsOneWidget);

    // The session ends while the review is open, for example a revoked token.
    await auth.logout();
    await app.waitForSignedOut();
    expect(find.byKey(const Key('reviewTitleField')), findsNothing);

    await app.login(b);
    await app.waitForOwnData(b);
    app.container.read(shellTabProvider.notifier).select(ShellTab.tasks);
    await _tap(app, 'scanTaskButton');
    await _waitFor(app, find.byKey(const Key('scannerGalleryButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scannerPreview')), findsNothing);
    expect(find.text(draftTitle), findsNothing);
    final stored = await db.collection('users/${b.uid}/tasks').get();
    expect(stored.docs.map((task) => task['title']), ['Beta task']);

    await auth.logout();
    await app.waitForSignedOut();
    expect(app.leaks, isEmpty);
  });
}

/// The running app, watched for anything that belongs to somebody else.
class _App {
  _App._(this.tester, this.students, this._observer);

  static Future<_App> start(
    WidgetTester tester,
    FirebaseEnvironment environment,
    List<_Student> students,
  ) async {
    final observer = _StreamObserver();
    await tester.pumpWidget(
      ProviderScope(
        observers: [observer],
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
    final app = _App._(tester, students, observer);
    await _waitFor(app, find.byKey(const Key('loginEmail')));
    // Listening all the time is the hardest case: nothing is disposed merely
    // because no screen shows it.
    for (final MapEntry(key: name, value: provider) in app._data.entries) {
      app.container.listen(
        provider,
        (_, value) => app._check(name, _describe(value.value)),
        fireImmediately: true,
      );
    }
    return app;
  }

  final WidgetTester tester;
  final List<_Student> students;
  final _StreamObserver _observer;
  final List<String> leaks = [];

  late final ProviderContainer container = ProviderScope.containerOf(
    tester.element(find.byType(StudyFlowApp)),
  );

  static final _week = LocalDate.fromDateTime(DateTime.now());
  final Map<String, ProviderListenable<AsyncValue<Object?>>> _data = {
    'profile': studentProfileProvider,
    'settings': userSettingsProvider,
    'timetable': timetableClassesProvider,
    'weekly availability': weeklyAvailabilityProvider,
    'upcoming overrides': upcomingOverridesProvider,
    'calendar overrides': calendarOverridesProvider(_week),
    'courses': coursesProvider,
    'archived courses': archivedCoursesProvider,
    'task courses': taskCoursesProvider,
    'tasks': tasksProvider,
    'planner availability': plannerAvailabilityInputProvider,
  };

  void _check(String where, String text) {
    final uid = container.read(currentUidProvider);
    for (final student in students) {
      if (student.uid == uid) continue;
      for (final mark in student.marks) {
        if (text.contains(mark)) {
          leaks.add('$where shows "$mark" to ${uid ?? 'nobody'}');
        }
      }
    }
  }

  /// Draws a frame and checks every text on it.
  Future<void> frame() async {
    await tester.pump(const Duration(milliseconds: 100));
    final onLogin = find.byKey(const Key('loginEmail')).evaluate().isNotEmpty;
    final texts = [
      for (final text in tester.widgetList<Text>(find.byType(Text)))
        text.data ?? text.textSpan?.toPlainText() ?? '',
      // On the login form the test itself types the next student's email.
      if (!onLogin)
        for (final field in tester.widgetList<EditableText>(
          find.byType(EditableText),
        ))
          field.controller.text,
    ];
    _check('screen', texts.join('\n'));
  }

  Future<void> login(_Student student) async {
    await _waitFor(this, find.byKey(const Key('loginEmail')));
    await tester.enterText(find.byKey(const Key('loginEmail')), student.email);
    await tester.enterText(find.byKey(const Key('loginPassword')), _password);
    await _tap(this, 'loginSubmit');
    await _waitFor(this, find.byType(NavigationBar));
    expect(container.read(currentUidProvider), student.uid);
  }

  /// Waits until every provider has loaded [student]'s own values.
  Future<void> waitForOwnData(_Student student) async {
    bool isOwn(ProviderListenable<AsyncValue<Object?>> provider) {
      final text = _describe(container.read(provider).value);
      return student.marks.any(text.contains);
    }

    for (var i = 0; i < 200 && !_data.values.every(isOwn); i++) {
      await frame();
    }
    expect(
      [
        for (final MapEntry(key: name, value: provider) in _data.entries)
          if (!isOwn(provider)) name,
      ],
      isEmpty,
      reason: 'not loaded for ${student.name}',
    );
  }

  Future<void> waitForSignedOut() async {
    await _waitFor(this, find.byKey(const Key('loginEmail')));
    // The server rejects a listener that is still open within this time
    // (about 0.2 s in the SFP-46 logs); that would fail the test as an
    // uncaught error.
    for (var i = 0; i < 30; i++) {
      await frame();
    }
    expect(container.read(currentUidProvider), isNull);
    for (final MapEntry(key: name, value: provider) in _data.entries) {
      expect(container.read(provider).value, isNull, reason: name);
    }
    expect(_observer.open, isEmpty, reason: 'streams left after sign-out');
  }
}

/// The per-account streams (`…Of` families) that are alive.
final class _StreamObserver extends ProviderObserver {
  final Set<Object> open = {};

  bool _isAccountStream(ProviderObserverContext context) =>
      context.provider is StreamProvider && context.provider.from != null;

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) {
    if (_isAccountStream(context)) open.add(context.provider);
  }

  @override
  void didDisposeProvider(ProviderObserverContext context) =>
      open.remove(context.provider);
}

/// The stored values inside [value], as text that contains the owner's marks.
String _describe(Object? value) => switch (value) {
  null => '',
  final Iterable<Object?> items => items.map(_describe).join(' '),
  final Map<Object?, Object?> map => _describe(map.values),
  StudentProfile(:final fullName, :final email, :final timeZone) =>
    '$fullName $email $timeZone',
  UserSettings(:final dailyLimitMinutes) => '#$dailyLimitMinutes',
  StudyAvailability(:final days) => _describe(days),
  AvailabilityOverride(:final availableSlots) => _describe(availableSlots),
  MinuteRange(:final startMinute) => '#$startMinute',
  TimetableClass(:final location) => '$location',
  Course(:final name) => name,
  AcademicTask(:final title) => title,
  PlannerAvailabilityInput(:final prefs) => '#${prefs.dailyLimitMinutes}',
  _ => throw ArgumentError('Describe ${value.runtimeType}'),
};

/// Copies a synthetic announcement into the cache, as `image_picker` does.
class _SyntheticGallery implements ScanImageSource {
  @override
  Future<String?> pick(ScanImageOrigin origin) async {
    final file = File(
      '${Directory.systemTemp.parent.path}/cache/'
      '3f2504e0-4f89-41d3-9a0c-0305e82c3325/notice.png',
    );
    await file.parent.create(recursive: true);
    await file.writeAsBytes(await _renderPng('Assignment 2: Login Screen'));
    return file.path;
  }

  @override
  Future<String?> recoverLost() async => null;
}

Future<void> _tap(_App app, String key) async {
  final finder = find.byKey(Key(key));
  await _waitFor(app, finder);
  await app.tester.pumpAndSettle();
  await app.tester.ensureVisible(finder);
  await app.tester.pumpAndSettle();
  await app.tester.tap(finder);
  await app.frame();
}

Future<void> _waitFor(_App app, Finder finder) async {
  for (var i = 0; i < 200; i++) {
    await app.frame();
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Timed out waiting for $finder');
}

Future<Uint8List> _renderPng(String text) async {
  const bounds = ui.Rect.fromLTWH(0, 0, 1400, 400);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, bounds)
    ..drawRect(bounds, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
  final paragraph =
      (ui.ParagraphBuilder(ui.ParagraphStyle(fontSize: 56, height: 1.6))
            ..pushStyle(ui.TextStyle(color: const ui.Color(0xFF000000)))
            ..addText(text))
          .build()
        ..layout(const ui.ParagraphConstraints(width: 1320));
  canvas.drawParagraph(paragraph, const ui.Offset(40, 60));
  final picture = recorder.endRecording();
  final image = await picture.toImage(1400, 400);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}
