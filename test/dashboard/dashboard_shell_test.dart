import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/app/shell_destinations.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/planner/presentation/screens/plan_review_screen.dart';

import 'dashboard_fakes.dart';

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  // D-054: a tab switch pushes no route, so the second tap of a double tap
  // lands on the Planner. It must not generate a proposal there.
  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(360, 800),
    Size(412, 732),
    Size(412, 915),
    Size(448, 998),
  ]) {
    for (final populated in [false, true]) {
      testWidgets('double tap on Plan generates nothing '
          '(${size.width}x${size.height}, ${populated ? 'data' : 'empty'})', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final data = DashboardData();
        if (populated) data.populate();
        await tester.pumpWidget(
          ProviderScope(
            overrides: data.overridesList,
            retry: (_, _) => null,
            child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
          ),
        );
        await tester.pumpAndSettle();
        final plan = find.byKey(const Key('dashboardPlan'));
        final container = ProviderScope.containerOf(tester.element(plan));
        final scroll = tester.state<ScrollableState>(
          find.ancestor(of: plan, matching: find.byType(Scrollable)).first,
        );
        var taps = 0;
        // Wherever Home is scrolled to when the student taps.
        for (
          var offset = 0.0;
          offset <= scroll.position.maxScrollExtent;
          offset += 20
        ) {
          container.read(shellTabProvider.notifier).select(ShellTab.home);
          scroll.position.jumpTo(offset);
          await tester.pumpAndSettle();
          if (plan.hitTestable().evaluate().isEmpty) continue;
          final at = tester.getCenter(plan);
          for (final gap in [50, 100, 250]) {
            container.read(shellTabProvider.notifier).select(ShellTab.home);
            await tester.pumpAndSettle(const Duration(milliseconds: 400));
            await tester.tapAt(at);
            await tester.pump(Duration(milliseconds: gap));
            await tester.tapAt(at);
            await tester.pumpAndSettle(const Duration(milliseconds: 400));
            taps++;
            expect(container.read(shellTabProvider), ShellTab.planner);
            expect(
              Navigator.of(tester.element(find.byType(AppShell))).canPop(),
              isFalse,
              reason:
                  'something opened; Home scrolled by $offset, '
                  'second tap after $gap ms',
            );
          }
        }
        expect(taps, greaterThan(0));
      });
    }
  }

  testWidgets('the page takes taps again after the double-tap time', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = DashboardData()..populate();
    await tester.pumpWidget(
      ProviderScope(
        overrides: data.overridesList,
        retry: (_, _) => null,
        child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dashboardPlan')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('plannerGenerate')));
    await tester.pumpAndSettle();
    expect(find.byType(PlanReviewScreen), findsOneWidget);
  });

  testWidgets('the bottom bar works at once after a switch', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: DashboardData().overridesList,
        retry: (_, _) => null,
        child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppShell)),
    );
    await tester.tap(find.text('Tasks').last);
    await tester.pump(const Duration(milliseconds: 50));
    expect(container.read(shellTabProvider), ShellTab.tasks);
    await tester.tap(find.text('Calendar').last);
    await tester.pumpAndSettle();
    expect(container.read(shellTabProvider), ShellTab.calendar);
  });
}
