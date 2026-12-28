// SF-034 (SFP-38): one student's whole journey through the finished app, then
// the A → B → A account switch, using only the app's own buttons.
//
// It starts the real `main()`: real Firebase bootstrap, repositories, planner,
// clock and notification plugin against the local emulators. After the
// in-process restart only the system photo picker is replaced, by a drawn
// announcement that ML Kit reads for real. The camera is not covered here.
//
// Run with the Auth + Firestore emulators and an Android emulator:
//   flutter test integration_test/app_smoke_emulator_test.dart
// Add --dart-define=SMOKE_SHOTS=true to pause on every view and print
// "SHOT <id>", so a script on the computer can take screenshots.

library;

import 'package:cloud_firestore/cloud_firestore.dart' hide Type;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/app/auth_gate.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firebase_environment.dart';
import 'package:studyflow/core/services/firestore_date_codec.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/presentation/screens/auth_flow_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/calendar_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/class_form_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/study_availability_screen.dart';
import 'package:studyflow/features/courses/presentation/screens/add_edit_course_screen.dart';
import 'package:studyflow/features/courses/presentation/screens/archived_courses_screen.dart';
import 'package:studyflow/features/courses/presentation/screens/course_details_screen.dart';
import 'package:studyflow/features/courses/presentation/screens/courses_screen.dart';
import 'package:studyflow/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:studyflow/features/notifications/presentation/screens/notification_preferences_screen.dart';
import 'package:studyflow/features/onboarding/presentation/screens/first_time_setup_screen.dart';
import 'package:studyflow/features/planner/presentation/screens/plan_review_screen.dart';
import 'package:studyflow/features/planner/presentation/screens/planner_screen.dart';
import 'package:studyflow/features/planner/presentation/screens/session_details_screen.dart';
import 'package:studyflow/features/profile/presentation/screens/profile_screen.dart';
import 'package:studyflow/features/scanner/presentation/screens/academic_scanner_screen.dart';
import 'package:studyflow/features/scanner/presentation/screens/extracted_task_review_screen.dart';
import 'package:studyflow/features/scanner/providers/scanner_providers.dart';
import 'package:studyflow/features/settings/presentation/screens/settings_screen.dart';
import 'package:studyflow/features/statistics/presentation/screens/statistics_screen.dart';
import 'package:studyflow/features/study_tracking/presentation/screens/focus_timer_screen.dart';
import 'package:studyflow/features/study_tracking/presentation/screens/manual_study_log_screen.dart';
import 'package:studyflow/features/tasks/presentation/screens/add_edit_task_screen.dart';
import 'package:studyflow/features/tasks/presentation/screens/task_details_screen.dart';
import 'package:studyflow/features/tasks/presentation/screens/task_draft_form_screen.dart';
import 'package:studyflow/features/tasks/presentation/screens/task_drafts_screen.dart';
import 'package:studyflow/features/tasks/presentation/screens/tasks_screen.dart';
import 'package:studyflow/features/tasks/presentation/widgets/task_card.dart';
import 'package:studyflow/main.dart' as app;
import 'package:studyflow/models/models.dart';

import 'support/demo_fixtures.dart';

const _shots = bool.fromEnvironment('SMOKE_SHOTS');
const _server = GetOptions(source: Source.server);

/// The approved inventory (docs/UI_UX_DESIGN.md).
final _inventory = {
  for (var i = 1; i <= 27; i++) 'S${i.toString().padLeft(2, '0')}',
};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a student\'s whole journey, a restart and A → B → A', (
    tester,
  ) async {
    final a = (
      email: DemoFixtures.uniqueEmail('amina'),
      name: 'Amina Alpha',
      course: 'Alpha Programming',
      task: 'Alpha report',
    );
    final b = (
      email: DemoFixtures.uniqueEmail('basel'),
      name: 'Basel Beta',
      course: 'Beta Physics',
    );
    final j = _Journey(tester);

    // ---------------------------------------------------------------- launch
    await app.main();
    await tester.pump();
    j.step('first launch');
    await j.arrive('S01', SplashScreen);
    expect(Firebase.apps, hasLength(1), reason: 'one Firebase app');
    final db = FirebaseFirestore.instance;
    expect(db.settings.host, contains(':8080'), reason: 'never the cloud');
    if (FirebaseAuth.instance.currentUser != null) {
      fail('Someone is signed in. Uninstall the app and run again.');
    }
    await j.arrive('S02', AuthFlowScreen, text: 'Welcome back');
    expect(find.byType(AppShell), findsNothing);

    // -------------------------------------------------- register and set up
    j.step('register');
    await j.tapKey('goToRegister');
    await j.waitFor(find.byKey(const Key('registerSubmit')));
    await j.arrive('S03', AuthFlowScreen);
    await j.register(name: a.name, email: a.email);
    await j.arrive('S04', FirstTimeSetupScreen);
    expect(find.byType(AppShell), findsNothing, reason: 'setup comes first');
    final uidA = FirebaseAuth.instance.currentUser!.uid;
    final userA = db.collection('users').doc(uidA);

    j.step('first-time setup');
    await j.enter('setupUniversity', 'Alpha University');
    await j.tapKey('setupNext');
    await j.waitFor(find.byKey(const Key('setupCourseName')));
    await j.enter('setupCourseName', a.course);
    await j.enter('setupCourseCode', 'CSC422');
    await j.tapKey('setupAddCourse');
    await j.tapKey('setupNext');
    await j.waitFor(find.byKey(const Key('setupDay-1')));
    // Wednesday stays free for the availability screen below. The weekend has
    // other default hours, so it stays free too.
    for (final day in [1, 2, 4, 5]) {
      await j.tapKey('setupDay-$day');
    }
    await j.tapKey('setupNext');
    await j.waitFor(find.text('Finish setup'));
    await j.tapKey('setupNext');
    await j.arrive('S05', DashboardScreen);
    expect(find.byType(FirstTimeSetupScreen), findsNothing);
    expect((await userA.get(_server))['onboardingCompleted'], isTrue);

    // ------------------------------------------------------ course and class
    j.step('courses, class and study time');
    await j.tab('Courses');
    await j.arrive('S06', CoursesScreen, text: a.course);
    await j.tap(find.text(a.course));
    await j.arrive('S07', CourseDetailsScreen, text: a.course);
    await j.tap(find.byTooltip('Edit course'));
    await j.arrive('S08', AddEditCourseScreen);
    await j.enter('courseInstructorField', 'Dr. Synthetic');
    await j.tapKey('courseSaveButton');
    await j.waitGone(find.byType(AddEditCourseScreen));
    await j.tapKey('courseAddClass');
    await j.arrive('S14', ClassFormScreen);
    await j.tapKey('classDay-3');
    await j.enter('classLocation', 'Alpha Hall');
    await j.tapKey('saveClass');
    await j.waitGone(find.byType(ClassFormScreen));
    await j.waitFor(find.textContaining('Alpha Hall'));
    await j.back(CourseDetailsScreen);
    await j.tap(find.text('Archived courses'));
    await j.arrive('S09', ArchivedCoursesScreen);
    await j.back(ArchivedCoursesScreen);

    await j.tab('Calendar');
    await j.arrive('S13', CalendarScreen);
    await j.tapKey('calendarOpenAvailability');
    await j.arrive('S15', StudyAvailabilityScreen);
    await j.tap(
      find.descendant(
        of: find.byKey(const Key('day-3')),
        matching: find.text('Add time'),
      ),
    );
    await j.tapKey('rangeOk');
    await j.tapKey('saveWeekly');
    await j.waitUntil(() async {
      final weekly = await userA
          .collection('availability')
          .doc('weekly')
          .get(_server);
      return weekly.exists && '${weekly.data()}'.contains('startMinute');
    }, 'the weekly study time');
    await j.back(StudyAvailabilityScreen);

    // ---------------------------------------------------------------- task
    j.step('task');
    await j.tab('Tasks');
    await j.arrive('S10', TasksScreen);
    await j.tap(find.byTooltip('Add task'));
    await j.arrive('S12', AddEditTaskScreen);
    await j.tapKey('taskCourseField');
    await j.tap(find.text(a.course).last);
    await j.enter('taskTitleField', a.task);
    await j.tapKey('taskDeadlineDateButton');
    await j.tap(find.byTooltip('Next month'));
    await j.tap(find.text('15').last);
    await j.tap(find.text('OK'));
    await j.tapKey('taskDeadlineTimeButton');
    await j.tap(find.text('OK'));
    await j.enter('taskEstimateField', '120');
    await j.tapKey('taskSaveButton');
    await j.waitGone(find.byType(AddEditTaskScreen));
    await j.waitFor(find.text(a.task));

    // -------------------------------------------------------------- drafts
    j.step('drafts: add, edit, delete');
    await j.tap(find.byTooltip('Drafts'));
    await j.arrive('S27', TaskDraftsScreen, text: 'No drafts yet');
    for (final title in ['Alpha idea', 'Alpha rubbish']) {
      await j.tap(find.byTooltip('Add draft'));
      await j.waitFor(find.byType(TaskDraftFormScreen));
      await j.enter('draftTitleField', title);
      await j.tapKey('draftSaveButton');
      await j.waitGone(find.byType(TaskDraftFormScreen));
      await j.waitFor(find.text(title));
    }
    await j.tap(find.text('Alpha idea'));
    await j.enter('draftTitleField', 'Alpha draft');
    await j.enter('draftNotesField', 'Alpha notes');
    await j.tapKey('draftSaveButton');
    await j.waitFor(find.text('Alpha notes'));
    await j.tap(find.byTooltip('Delete draft Alpha rubbish'));
    await j.tap(find.widgetWithText(FilledButton, 'Delete'));
    await j.waitGone(find.byTooltip('Delete draft Alpha rubbish'));
    await j.back(TaskDraftsScreen);

    // ------------------------------------------------------------- planner
    j.step('plan: generate, review, accept');
    await j.tab('Planner');
    await j.arrive('S16', PlannerScreen);
    Future<Map<String, StudySession>> sessions() async => {
      for (final d
          in (await userA.collection('studySessions').get(_server)).docs)
        d.id: StudySession(
          id: d.id,
          taskId: d['taskId'] as String,
          courseId: d['courseId'] as String,
          startAt: (d['startAt'] as Timestamp).toDate().toUtc(),
          endAt: (d['endAt'] as Timestamp).toDate().toUtc(),
          plannedMinutes: d['plannedMinutes'] as int,
          status: SessionStatus.values.byName(d['status'] as String),
          isPinned: d['isPinned'] as bool,
          planRevision: d['planRevision'] as int,
        ),
    };
    await j.tapKey('plannerGenerate');
    await j.waitFor(find.byKey(const Key('planAccept')));
    await j.arrive('S17', PlanReviewScreen);
    expect(await sessions(), isEmpty, reason: 'nothing saved before accept');
    await j.tapKey('planAccept');
    await j.waitGone(find.byType(PlanReviewScreen));
    final accepted = await sessions();
    expect(
      accepted.values.fold(0, (total, s) => total + s.plannedMinutes),
      120,
      reason: 'the plan covers the task',
    );
    final task = (await userA.collection('tasks').get(_server)).docs.single;
    expect(task['remainingMinutes'], 120, reason: 'planning logs nothing');

    j.step('plan: move a session');
    LocalDate localDay(StudySession s) => LocalDate.fromDateTime(
      TimeZoneConverter.utcToLocal(s.startAt, 'Africa/Cairo'),
    );
    // The usual study days have the same hours, so a session of such a
    // day fits on any free one of them, whenever this test runs.
    bool isUsual(LocalDate d) => d.isoWeekday != DateTime.wednesday;
    final moving =
        (accepted.values.where((s) => isUsual(localDay(s))).toList()
              ..sort((x, y) => x.startAt.compareTo(y.startAt)))
            .last;
    final day = localDay(moving);
    final busy = accepted.values.map(localDay).toSet();
    final target =
        [
          for (var i = 1; i < 7; i++)
            LocalDate.fromDateTime(
              TimeZoneConverter.utcToLocal(
                DateTime.now().toUtc(),
                'Africa/Cairo',
              ),
            ).addDays(i),
        ].firstWhere(
          (d) =>
              !busy.contains(d) &&
              isUsual(d) &&
              d.isoWeekday <= DateTime.friday,
        );
    await j.tapKey('plannerDay-${day.toIsoString()}');
    await j.tapKey('plannerSession-${moving.id}');
    await j.arrive('S18', SessionDetailsScreen, text: a.task);
    await j.tapKey('sessionMove');
    await j.tapKey('moveDay-${target.toIsoString()}');
    await j.tapKey('moveSave');
    await j.waitGone(find.byType(SessionDetailsScreen));
    final moved = (await sessions())[moving.id]!;
    expect(localDay(moved), target);
    expect(moved.isPinned, isTrue);
    expect(moved.plannedMinutes, moving.plannedMinutes);

    // ------------------------------------------------------- study tracking
    j.step('focus timer');
    await j.tapKey('plannerDay-${target.toIsoString()}');
    await j.tapKey('plannerSession-${moving.id}');
    await j.tapKey('sessionStartTimer');
    await j.arrive('S21', FocusTimerScreen, text: a.task);
    await j.tapKey('focusTimerStartButton');
    await j.wait(const Duration(seconds: 35)); // Rounds to one minute.
    await j.tapKey('focusTimerFinishButton');
    await j.tap(find.text('End & log'));
    await j.waitFor(find.byKey(const Key('focusTimerCompleteMessage')));
    await j.tapKey('focusTimerDoneButton');
    await j.waitGone(find.byType(FocusTimerScreen));
    expect((await sessions())[moving.id]!.status, SessionStatus.completed);
    expect((await task.reference.get(_server))['remainingMinutes'], 119);
    expect((await task.reference.get(_server))['status'], 'pending');

    j.step('manual study log from the task');
    await j.tab('Tasks');
    await j.tap(find.byType(TaskCard));
    await j.arrive('S11', TaskDetailsScreen, text: a.task);
    await j.tapKey('logTimeButton');
    await j.arrive('S22', ManualStudyLogScreen);
    await j.enter('manualLogMinutesField', '30');
    await j.tapKey('manualLogSaveButton');
    await j.waitGone(find.byType(ManualStudyLogScreen));
    expect((await task.reference.get(_server))['remainingMinutes'], 89);
    await j.back(TaskDetailsScreen);
    expect((await userA.collection('studyLogs').get(_server)).docs.length, 2);

    j.step('statistics and Home');
    await j.tab('Home');
    await j.waitFor(find.textContaining('31 min studied'));
    await j.tapKey('dashboardStatistics');
    await j.arrive('S23', StatisticsScreen);
    await j.waitFor(find.textContaining('31 min'));
    await j.back(StatisticsScreen);

    // --------------------------------------------- settings and reminders
    j.step('settings and reminders');
    final plugin = FlutterLocalNotificationsPlugin();
    await j.waitUntil(
      () async => (await plugin.pendingNotificationRequests()).isNotEmpty,
      'reminders of the plan',
    );
    await j.tapKey('profileButton');
    await j.arrive('S24', ProfileScreen, text: a.name);
    await j.tapKey('openSettings');
    await j.arrive('S25', SettingsScreen);
    await j.tapKey('theme-dark');
    await j.waitUntil(
      () async => j.app.themeMode == ThemeMode.dark,
      'the dark theme',
    );
    await j.tapKey('notificationPreferences');
    await j.arrive('S26', NotificationPreferencesScreen);
    await j.tapKey('notify-deadline');
    await j.waitUntil(() async {
      final settings = await userA
          .collection('settings')
          .doc('main')
          .get(_server);
      final stored = UserSettings.fromMap(
        map: settings.data()!,
        dateCodec: firestoreDateCodec,
      );
      return stored.theme == ThemePreference.dark &&
          !stored.notifications.isEnabled(NotificationType.deadline);
    }, 'the stored theme and reminder switch');

    // ------------------------------------------------- restart and scanner
    j.step('restart restores the session');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          firebaseEnvironmentProvider.overrideWithValue(
            FirebaseEnvironment.fromBuild(isReleaseBuild: kReleaseMode),
          ),
          scanImageSourceProvider.overrideWithValue(
            SyntheticGallery(
              'CSC422\nAssignment 2: Alpha login\n'
              'Deadline: 15/01/${DateTime.now().year + 1} 11:59 PM\n'
              'Submit on Moodle.',
            ),
          ),
        ],
        child: const StudyFlowApp(),
      ),
    );
    expect(find.byType(SplashScreen), findsOneWidget);
    final restart = Stopwatch()..start();
    while (find.byType(AppShell).evaluate().isEmpty) {
      expect(find.byType(AuthFlowScreen), findsNothing);
      expect(restart.elapsed, lessThan(const Duration(seconds: 60)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await j.waitFor(find.textContaining('31 min studied'));
    expect(j.app.themeMode, ThemeMode.dark);

    j.step('scanner: discard, then save one task');
    await j.tab('Tasks');
    await j.tapKey('scanTaskButton');
    await j.arrive('S19', AcademicScannerScreen);
    await j.scan();
    await j.arrive('S20', ExtractedTaskReviewScreen);
    await j.tapKey('reviewDiscardButton');
    await j.tap(find.text('Discard').last);
    await j.waitGone(find.byType(ExtractedTaskReviewScreen));
    expect((await userA.collection('tasks').get(_server)).docs, hasLength(1));
    await j.scan();
    await j.enter('reviewTitleField', 'Alpha scanned task');
    await j.enter('reviewEstimateField', '60');
    await j.tapKey('reviewPriority_medium');
    await j.tapKey('reviewConfirmedCheckbox');
    await j.tapKey('reviewSaveButton');
    await j.waitFor(find.text('Task saved.'));
    await j.waitGone(find.byType(AcademicScannerScreen));
    await j.waitFor(find.text('Alpha scanned task'));
    final scanned = (await userA.collection('tasks').get(_server)).docs
        .where((d) => d['source'] == 'ocr');
    expect(scanned, hasLength(1), reason: 'exactly one task per scan');

    expect(j.visited, _inventory, reason: 'all 27 views were opened');

    // --------------------------------------------------------- A → B → A
    j.step('log out');
    await j.logOut();
    await j.waitUntil(
      () async => (await plugin.pendingNotificationRequests()).isEmpty,
      'no reminders after logging out',
    );
    expect(j.app.themeMode, ThemeMode.system, reason: 'theme was A\'s');

    j.step('wrong password');
    await j.enter('loginEmail', a.email);
    await j.enter('loginPassword', 'Wrong-password1');
    await j.tapKey('loginSubmit');
    await j.waitFor(find.byKey(const Key('authError')));
    expect(find.byType(AppShell), findsNothing);

    j.step('B registers and sees nothing of A');
    final leaks = <String>{};
    var forbidden = <String>[a.name, a.email, 'Alpha'];
    SchedulerBinding.instance.addPersistentFrameCallback((_) {
      for (final mark in forbidden) {
        final found = find.textContaining(mark, skipOffstage: false);
        if (found.evaluate().isNotEmpty) leaks.add(mark);
      }
    });
    await tester.enterText(find.byKey(const Key('loginEmail')), '');
    await tester.pump();
    leaks.clear(); // The address A's last login attempt left in the form.
    await j.tapKey('goToRegister');
    await j.waitFor(find.byKey(const Key('registerSubmit')));
    await j.register(name: b.name, email: b.email);
    await j.waitFor(find.byType(FirstTimeSetupScreen));
    await j.tapKey('skipSetup');
    await j.waitFor(find.byType(DashboardScreen));
    final uidB = FirebaseAuth.instance.currentUser!.uid;
    expect(uidB, isNot(uidA));
    for (final tab in ['Courses', 'Tasks', 'Calendar', 'Planner', 'Home']) {
      await j.tab(tab);
      await j.wait(const Duration(milliseconds: 500));
      if (tab == 'Tasks') {
        await j.tap(find.byTooltip('Drafts'));
        await j.waitFor(find.text('No drafts yet'));
        await j.back(TaskDraftsScreen);
      }
    }
    expect(j.app.themeMode, ThemeMode.system);
    for (final path in ['', '/tasks/${task.id}', '/settings/main']) {
      await expectLater(
        db.doc('users/$uidA$path').get(_server),
        throwsA(
          isA<FirebaseException>().having(
            (error) => error.code,
            'code',
            'permission-denied',
          ),
        ),
      );
    }
    await j.tab('Courses');
    await j.tap(find.text('Add course'));
    await j.enter('courseNameField', b.course);
    await j.tapKey('courseSaveButton');
    await j.waitFor(find.text(b.course));
    await j.tab('Home');
    await j.logOut();
    expect(leaks, isEmpty, reason: 'B never saw A');

    j.step('A returns to the same data');
    forbidden = [];
    await tester.pump();
    leaks.clear();
    forbidden = [b.name, b.email, 'Beta'];
    await tester.enterText(find.byKey(const Key('loginEmail')), a.email);
    await j.enter('loginPassword', demoPassword);
    await j.tapKey('loginSubmit');
    await j.waitFor(find.byType(DashboardScreen));
    await j.waitFor(find.textContaining('31 min studied'));
    expect(find.byType(FirstTimeSetupScreen), findsNothing);
    expect(j.app.themeMode, ThemeMode.dark);
    await j.tab('Tasks');
    await j.waitFor(find.text(a.task));
    await j.waitFor(find.text('Alpha scanned task'));
    await j.tap(find.byTooltip('Drafts'));
    await j.waitFor(find.text('Alpha draft'));
    await j.waitFor(find.text('Alpha notes'));
    await j.back(TaskDraftsScreen);
    await j.tab('Courses');
    await j.waitFor(find.text(a.course));
    expect(leaks, isEmpty, reason: 'A never saw B');
    expect(Firebase.apps, hasLength(1), reason: 'still one Firebase app');

    await j.tab('Home');
    await j.logOut();
    forbidden = [];
  }, timeout: const Timeout(Duration(minutes: 12)));
}

/// Drives the app the way a student does and records the views reached.
class _Journey {
  _Journey(this.tester);

  final WidgetTester tester;
  final visited = <String>{};

  MaterialApp get app => tester.widget(find.byType(MaterialApp));

  void step(String name) => debugPrint('SMOKE $name');

  /// [screen] is open, and shows [text] if given.
  Future<void> arrive(String id, Type screen, {String? text}) async {
    await waitFor(find.byType(screen));
    if (text != null) await waitFor(find.text(text));
    visited.add(id);
    if (!_shots || id == 'S01') return;
    await wait(const Duration(milliseconds: 700));
    debugPrint('SHOT $id');
    await wait(const Duration(milliseconds: 2500));
  }

  Future<void> tap(Finder finder) async {
    await waitFor(finder);
    // A SnackBar can lie over the button.
    await waitGone(find.byType(SnackBar));
    await tester.pumpAndSettle();
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> tapKey(String key) => tap(find.byKey(Key(key)));

  Future<void> enter(String key, String text) async {
    final finder = find.byKey(Key(key));
    await waitFor(finder);
    await tester.pumpAndSettle();
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.enterText(finder, text);
    // Close the phone's keyboard, which would cover the next button.
    FocusManager.instance.primaryFocus?.unfocus();
    await wait(const Duration(milliseconds: 400));
  }

  Future<void> tab(String label) => tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
  );

  /// Android Back leaves [screen].
  Future<void> back(Type screen) async {
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await waitGone(find.byType(screen));
  }

  Future<void> register({required String name, required String email}) async {
    await enter('registerName', name);
    await enter('registerEmail', email);
    await enter('registerPassword', demoPassword);
    await enter('registerConfirm', demoPassword);
    await tapKey('registerSubmit');
  }

  Future<void> scan() async {
    await tapKey('scannerGalleryButton');
    await waitFor(
      find.byWidgetPredicate(
        (widget) =>
            widget.key == const Key('scannerScanButton') &&
            (widget as ButtonStyleButton).enabled,
      ),
    );
    await tapKey('scannerScanButton');
    await waitFor(find.byKey(const Key('reviewTitleField')));
  }

  Future<void> logOut() async {
    await tapKey('profileButton');
    await tapKey('profileLogout');
    await waitFor(find.text('Log out?'));
    await tap(find.text('Log out').last);
    await waitFor(find.byKey(const Key('loginEmail')));
    expect(find.byType(AppShell, skipOffstage: false), findsNothing);
    expect(find.byType(ProfileScreen, skipOffstage: false), findsNothing);
  }

  Future<void> wait(Duration time) async {
    final end = DateTime.now().add(time);
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> waitFor(Finder finder) =>
      waitUntil(() async => finder.evaluate().isNotEmpty, '$finder');

  Future<void> waitGone(Finder finder) =>
      waitUntil(() async => finder.evaluate().isEmpty, 'no $finder');

  Future<void> waitUntil(Future<bool> Function() done, String what) async {
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (!await done()) {
      if (DateTime.now().isAfter(deadline)) fail('Timed out waiting for $what');
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}
