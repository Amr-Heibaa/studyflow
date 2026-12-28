import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/app/auth_gate.dart';
import 'package:studyflow/app/shell_destinations.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/features/calendar/presentation/screens/calendar_screen.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/auth/presentation/screens/auth_flow_screen.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/courses/presentation/screens/courses_screen.dart';
import 'package:studyflow/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:studyflow/features/scanner/presentation/screens/academic_scanner_screen.dart';
import 'package:studyflow/features/planner/presentation/screens/planner_screen.dart';
import 'package:studyflow/features/settings/providers/theme_providers.dart';
import 'package:studyflow/features/tasks/presentation/screens/tasks_screen.dart';

import '../auth/fake_auth_repository.dart';

import '../notifications/fake_local_notifications.dart';
import 'test_harness.dart';

const _labels = ['Home', 'Courses', 'Tasks', 'Calendar', 'Planner'];

Finder _navLabel(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

void main() {
  group('signed-out gate', () {
    testWidgets('shows the login screen, not the shell', (tester) async {
      await pumpStudyFlowApp(tester);

      expect(find.byType(AuthFlowScreen), findsOneWidget);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byKey(const Key('devPreviewButton')), findsNothing);
    });

    testWidgets('unknown status shows the splash', (tester) async {
      // A spinner never settles, so pump once instead of pumpAndSettle.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            authStatusProvider.overrideWithValue(AuthStatus.unknown),
            localNotificationsProvider.overrideWithValue(
              FakeLocalNotifications(),
            ),
          ],
          child: const StudyFlowApp(),
        ),
      );
      await tester.pump();
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    });
  });

  group('signed-in shell', () {
    final signedIn = [
      authStatusProvider.overrideWithValue(AuthStatus.signedIn),
    ];

    testWidgets('shows five destinations in the approved order', (
      tester,
    ) async {
      await pumpStudyFlowApp(tester, overrides: signedIn);

      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(
        bar.destinations
            .cast<NavigationDestination>()
            .map((d) => d.label)
            .toList(),
        _labels,
      );
      expect(bar.selectedIndex, 0);
      expect(find.text('Development preview · not signed in'), findsNothing);
    });

    testWidgets('each destination opens its registered screen', (tester) async {
      await pumpStudyFlowApp(tester, overrides: signedIn);

      for (final label in _labels) {
        await tester.tap(_navLabel(label));
        await tester.pumpAndSettle();
        if (label == 'Courses') {
          expect(find.byType(CoursesScreen), findsOneWidget);
        } else if (label == 'Tasks') {
          expect(find.byType(TasksScreen), findsOneWidget);
        } else if (label == 'Calendar') {
          expect(find.byType(CalendarScreen), findsOneWidget);
        } else if (label == 'Planner') {
          expect(find.byType(PlannerScreen), findsOneWidget);
        } else {
          expect(find.byType(DashboardScreen), findsOneWidget);
        }
        final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(bar.selectedIndex, _labels.indexOf(label));
      }
    });

    testWidgets('Home shortcuts open their tabs, and Back returns to Home', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 4200);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      await pumpStudyFlowApp(tester, overrides: signedIn);

      for (final (shortcut, tab) in [
        ('dashboardPlan', 'Planner'),
        ('dashboardClassesLink', 'Calendar'),
        ('dashboardUpcomingLink', 'Tasks'),
      ]) {
        await tester.tap(find.byKey(Key(shortcut)));
        await tester.pumpAndSettle();
        NavigationBar bar() =>
            tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(bar().selectedIndex, _labels.indexOf(tab), reason: shortcut);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(bar().selectedIndex, 0);
      }

      // A double tap opens one scanner.
      final scan = tester.getCenter(find.byKey(const Key('dashboardScan')));
      for (final gap in const [0, 100]) {
        await tester.tapAt(scan);
        if (gap > 0) {
          // The first frame only builds the scanner; then it slides in.
          await tester.pump();
          await tester.pump(Duration(milliseconds: gap));
        }
        await tester.tapAt(scan);
        await tester.pumpAndSettle();
        expect(
          find.byType(AcademicScannerScreen, skipOffstage: false),
          findsOneWidget,
          reason: '$gap ms',
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('keeps each tab state while switching (IndexedStack)', (
      tester,
    ) async {
      final fakes = [
        for (final tab in ShellTab.values)
          ShellDestination(
            tab: tab,
            label: tab.name,
            icon: Icons.circle_outlined,
            selectedIcon: Icons.circle,
            builder: (_) =>
                Scaffold(body: TextField(key: ValueKey('field-${tab.name}'))),
          ),
      ];
      await pumpStudyFlowApp(
        tester,
        overrides: [
          ...signedIn,
          shellDestinationsProvider.overrideWithValue(fakes),
        ],
      );

      await tester.tap(_navLabel('courses'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('field-courses')),
        'draft kept',
      );

      await tester.tap(_navLabel('planner'));
      await tester.pumpAndSettle();
      await tester.tap(_navLabel('courses'));
      await tester.pumpAndSettle();

      expect(find.text('draft kept'), findsOneWidget);
      expect(find.byType(IndexedStack), findsOneWidget);
    });

    testWidgets('shellTabProvider switches tabs programmatically', (
      tester,
    ) async {
      await pumpStudyFlowApp(tester, overrides: signedIn);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );

      container.read(shellTabProvider.notifier).select(ShellTab.calendar);
      await tester.pumpAndSettle();

      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.selectedIndex, 3);
    });

    testWidgets('Android back on a non-Home tab returns to Home', (
      tester,
    ) async {
      await pumpStudyFlowApp(tester, overrides: signedIn);
      await tester.tap(_navLabel('Tasks'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.selectedIndex, 0);
    });
  });

  group('accessibility and layout', () {
    final signedIn = [
      authStatusProvider.overrideWithValue(AuthStatus.signedIn),
    ];

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('shell meets tap-target, label and contrast guidelines '
          '(${mode.name})', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpStudyFlowApp(
          tester,
          overrides: [...signedIn, themeModeProvider.overrideWithValue(mode)],
        );

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });

      testWidgets('login screen meets guidelines (${mode.name})', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pumpStudyFlowApp(
          tester,
          overrides: [themeModeProvider.overrideWithValue(mode)],
        );

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }

    testWidgets('small phone with 2x text renders without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpStudyFlowApp(tester);
      expect(tester.takeException(), isNull, reason: 'login screen');

      await tester.ensureVisible(find.byKey(const Key('goToRegister')));
      await tester.tap(find.byKey(const Key('goToRegister')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'register screen');

      await tester.pumpWidget(const SizedBox());
      await pumpStudyFlowApp(
        tester,
        auth: FakeAuthRepository(
          signedIn: const AuthUser(uid: 'u1', email: 'a@example.test'),
        ),
      );
      for (final label in _labels) {
        await tester.tap(_navLabel(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$label tab');
      }
    });
  });
}
