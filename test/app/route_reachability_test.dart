// SF-034 (SFP-38): every view S01–S27 is opened the way a student opens it,
// through the real app root, auth gate and buttons, and left again with Back.
// Fakes stand in for Firebase, the photo picker and OCR.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/app/auth_gate.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/presentation/screens/auth_flow_screen.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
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
import 'package:studyflow/features/profile/providers/profile_providers.dart';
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
import 'package:studyflow/features/tasks/providers/task_draft_providers.dart';
import 'package:studyflow/models/models.dart';

import '../auth/fake_auth_repository.dart';
import '../dashboard/dashboard_fakes.dart';
import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';
import '../notifications/fake_local_notifications.dart';
import '../scanner/scanner_test_support.dart';
import '../tasks/task_draft_test_support.dart';

/// The approved inventory (docs/UI_UX_DESIGN.md).
final _inventory = {
  for (var i = 1; i <= 27; i++) 'S${i.toString().padLeft(2, '0')}',
};

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  // The whole journey on a common phone, and on a small one with large text:
  // an overflow anywhere fails it.
  for (final (size, textScale, brightness) in const [
    (Size(412, 915), 1.0, Brightness.light),
    (Size(412, 915), 1.0, Brightness.dark),
    (Size(360, 640), 1.3, Brightness.light),
    (Size(320, 568), 2.0, Brightness.dark),
  ]) {
    testWidgets('all 27 views are reached through the app '
        '(${size.width.toInt()}x${size.height.toInt()}, text $textScale, '
        '${brightness.name})', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      final folder = await tester.runAsync(
        () => Directory.systemTemp.createTemp('routes_'),
      );
      final image = (await tester.runAsync(
        () => writeFile('${folder!.path}/a.png'),
      ))!.path;
      addTearDown(() => folder!.delete(recursive: true));
      final picker = FakeScanImageSource()..returns(image);
      final ocr = FakeTextRecognitionService()
        ..returns('Assignment 2: Login\nDeadline: 15/01/2027 11:59 PM');

      final auth = FakeAuthRepository();
      final data = DashboardData()..populate();
      // The account the register form creates.
      final students = FakeStudentRepository(
        seed: buildStudentProfile().copyWithUid('uid-1'),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(auth),
            studentRepositoryProvider.overrideWithValue(students),
            localNotificationsProvider.overrideWithValue(
              FakeLocalNotifications(),
            ),
            scanImageSourceProvider.overrideWithValue(picker),
            scanImageStoreProvider.overrideWithValue(FakeScanImageStore()),
            textRecognitionServiceFactoryProvider.overrideWithValue(() => ocr),
            taskDraftRepositoryProvider.overrideWithValue(
              FakeTaskDraftRepository(),
            ),
            ...data.dataOverrides,
          ],
          child: const StudyFlowApp(),
        ),
      );

      final visited = <String>{};
      void arrived(String id, Type screen) {
        expect(find.byType(screen), findsOneWidget, reason: '$id is open');
        expect(tester.takeException(), isNull, reason: '$id drew cleanly');
        visited.add(id);
      }

      Future<void> tap(Finder finder) async {
        // A list builds a button only once the student scrolls near it.
        for (final list
            in tester
                .stateList<ScrollableState>(find.byType(Scrollable))
                .toList()) {
          if (finder.evaluate().isNotEmpty) break;
          if (list.position.axis != Axis.vertical) continue;
          while (finder.evaluate().isEmpty && list.position.extentAfter > 0) {
            list.position.jumpTo(
              math.min(
                list.position.pixels + 150,
                list.position.maxScrollExtent,
              ),
            );
            await tester.pumpAndSettle();
          }
        }

        // A message covers what is under it until it goes away.
        if (find.byType(SnackBar).evaluate().isNotEmpty) {
          await tester.pump(const Duration(seconds: 10));
          await tester.pumpAndSettle();
        }
        // Centred: with large text a card can be taller than its list.
        await Scrollable.ensureVisible(
          tester.element(finder.first),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(finder.first);
        await tester.pumpAndSettle();
      }

      Future<void> tapKey(String key) => tap(find.byKey(Key(key)));

      /// Opens a pushed view, then leaves it with the system Back button.
      Future<void> visit(
        String id,
        Type screen,
        Finder entry, {
        Future<void> Function()? inside,
      }) async {
        await tap(entry);
        arrived(id, screen);
        await inside?.call();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(screen), findsNothing, reason: 'Back leaves $id');
      }

      Future<void> openTab(String label) => tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(label),
        ),
      );

      // Signed out: nothing behind the login screen is built.
      arrived('S01', SplashScreen);
      await tester.pumpAndSettle();
      arrived('S02', AuthFlowScreen);
      expect(find.byKey(const Key('loginSubmit')), findsOneWidget);
      expect(find.byType(AppShell), findsNothing);
      await tapKey('goToRegister');
      expect(find.byKey(const Key('registerSubmit')), findsOneWidget);
      arrived('S03', AuthFlowScreen);

      // A new account goes to first-time setup, not to the tabs.
      for (final MapEntry(key: field, value: text) in {
        'registerName': 'Maya Adel',
        'registerEmail': 'maya@example.test',
        'registerPassword': 'Password1',
        'registerConfirm': 'Password1',
      }.entries) {
        await tester.enterText(find.byKey(Key(field)), text);
      }
      await tapKey('registerSubmit');
      arrived('S04', FirstTimeSetupScreen);
      expect(find.byType(AppShell), findsNothing);
      await tapKey('skipSetup');

      // Home.
      arrived('S05', DashboardScreen);
      expect(find.byType(FirstTimeSetupScreen), findsNothing);
      await visit(
        'S23',
        StatisticsScreen,
        find.byKey(const Key('dashboardStatistics')),
      );
      await visit(
        'S24',
        ProfileScreen,
        find.byKey(const Key('profileButton')),
        inside: () => visit(
          'S25',
          SettingsScreen,
          find.byKey(const Key('openSettings')),
          inside: () => visit(
            'S26',
            NotificationPreferencesScreen,
            find.byKey(const Key('notificationPreferences')),
          ),
        ),
      );

      // Courses.
      await openTab('Courses');
      arrived('S06', CoursesScreen);
      await visit(
        'S07',
        CourseDetailsScreen,
        find.text(data.courses.value.single.name),
        inside: () =>
            visit('S08', AddEditCourseScreen, find.byTooltip('Edit course')),
      );
      await visit('S09', ArchivedCoursesScreen, find.text('Archived courses'));

      // Tasks and the scanner.
      await openTab('Tasks');
      arrived('S10', TasksScreen);
      await visit(
        'S11',
        TaskDetailsScreen,
        find.descendant(
          of: find.byType(TasksScreen),
          matching: find.byType(TaskCard),
        ),
        inside: () async {
          await visit('S12', AddEditTaskScreen, find.byTooltip('Edit task'));
          await visit(
            'S22',
            ManualStudyLogScreen,
            find.byKey(const Key('logTimeButton')),
          );
        },
      );
      await visit(
        'S27',
        TaskDraftsScreen,
        find.byTooltip('Drafts'),
        inside: () =>
            visit('S27', TaskDraftFormScreen, find.byTooltip('Add draft')),
      );
      await tapKey('scanTaskButton');
      arrived('S19', AcademicScannerScreen);
      await tapKey('scannerGalleryButton');
      await tapKey('scannerScanButton');
      arrived('S20', ExtractedTaskReviewScreen);
      await tapKey('reviewDiscardButton');
      await tap(find.text('Discard').last);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AcademicScannerScreen), findsNothing);

      // Calendar.
      await openTab('Calendar');
      arrived('S13', CalendarScreen);
      await visit(
        'S14',
        ClassFormScreen,
        find.byKey(const Key('calendarAddClass')),
      );
      await visit(
        'S15',
        StudyAvailabilityScreen,
        find.byKey(const Key('calendarOpenAvailability')),
      );

      // Planner.
      await openTab('Planner');
      arrived('S16', PlannerScreen);
      await visit(
        'S15',
        StudyAvailabilityScreen,
        find.descendant(
          of: find.byType(PlannerScreen),
          matching: find.byTooltip('Study availability'),
        ),
      );
      await visit(
        'S17',
        PlanReviewScreen,
        find.byKey(const Key('plannerGenerate')),
      );
      await visit(
        'S18',
        SessionDetailsScreen,
        find.byKey(const Key('plannerSession-next')),
        inside: () async {
          await visit(
            'S21',
            FocusTimerScreen,
            find.byKey(const Key('sessionStartTimer')),
          );
          await visit(
            'S22',
            ManualStudyLogScreen,
            find.byKey(const Key('sessionLogManually')),
          );
        },
      );

      expect(visited, _inventory);

      // Back on another tab returns to Home; logging out leaves nothing behind.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);
      await auth.logout();
      await tester.pumpAndSettle();
      expect(find.byType(AuthFlowScreen), findsOneWidget);
      expect(find.byType(AppShell, skipOffstage: false), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AuthFlowScreen), findsOneWidget);
      expect(find.byType(AppShell, skipOffstage: false), findsNothing);
    });
  }

  testWidgets('a double tap opens one screen', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = DashboardData()..populate();
    await tester.pumpWidget(
      ProviderScope(
        overrides: data.overridesList,
        child: const MaterialApp(home: AppShell()),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byKey(const Key('dashboardStatistics'));
    final at = tester.getCenter(button);
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(find.byType(StatisticsScreen, skipOffstage: false), findsOneWidget);
  });
}

extension on StudentProfile {
  /// `copyWith` keeps the UID on purpose; a test account needs its own.
  StudentProfile copyWithUid(String uid) => StudentProfile(
    uid: uid,
    fullName: fullName,
    email: email,
    timeZone: timeZone,
    onboardingCompleted: false,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );
}
