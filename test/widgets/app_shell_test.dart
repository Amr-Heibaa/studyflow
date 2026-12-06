import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/app/auth_gate.dart';
import 'package:studyflow/app/shell_destinations.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/theme/theme_mode_provider.dart';

import 'test_harness.dart';

const _labels = ['Home', 'Courses', 'Tasks', 'Calendar', 'Planner'];

Finder _navLabel(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

void main() {
  group('signed-out placeholder', () {
    testWidgets('shows the auth placeholder, not the shell', (tester) async {
      await pumpStudyFlowApp(tester);

      expect(find.byType(AuthPlaceholderScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Sign-in is not available yet'), findsOneWidget);
      expect(find.text('PLACEHOLDER'), findsOneWidget);
    });

    testWidgets('unknown status shows the loading view', (tester) async {
      // A spinner never settles, so pump once instead of pumpAndSettle.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authStatusProvider.overrideWithValue(AuthStatus.unknown)],
          child: const StudyFlowApp(),
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('debug-only preview opens the shell and can be exited', (
      tester,
    ) async {
      expect(kDebugMode, isTrue, reason: 'tests run in debug mode');
      final handle = tester.ensureSemantics();
      await pumpStudyFlowApp(tester);

      await tester.tap(find.byKey(const Key('devPreviewButton')));
      await tester.pumpAndSettle();
      expect(find.byType(AppShell), findsOneWidget);
      expect(find.text('Development preview · not signed in'), findsOneWidget);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();

      await tester.tap(find.text('Exit'));
      await tester.pumpAndSettle();
      expect(find.byType(AuthPlaceholderScreen), findsOneWidget);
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

    testWidgets('each destination opens its placeholder screen', (
      tester,
    ) async {
      await pumpStudyFlowApp(tester, overrides: signedIn);

      for (final label in _labels) {
        await tester.tap(_navLabel(label));
        await tester.pumpAndSettle();
        expect(
          find.text('$label is not implemented yet'),
          findsOneWidget,
          reason: '$label tab',
        );
        final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(bar.selectedIndex, _labels.indexOf(label));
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
        await pumpStudyFlowApp(tester, overrides: signedIn);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(AppShell)),
        );
        container.read(themeModeProvider.notifier).setMode(mode);
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });

      testWidgets('auth placeholder meets guidelines (${mode.name})', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pumpStudyFlowApp(tester);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(AuthPlaceholderScreen)),
        );
        container.read(themeModeProvider.notifier).setMode(mode);
        await tester.pumpAndSettle();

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
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.byKey(const Key('devPreviewButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('devPreviewButton')));
      await tester.pumpAndSettle();
      for (final label in _labels) {
        await tester.tap(_navLabel(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$label tab');
      }
    });
  });
}
