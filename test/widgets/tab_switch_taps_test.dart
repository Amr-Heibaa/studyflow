import 'dart:ui' show GestureSettings;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/app/shell_destinations.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';

/// Taps around a tab switch (D-054). Every fake tab is a scrolling list of
/// full-width buttons, so each point of the page has something to press.
void main() {
  late List<String> pressed;
  late Map<ShellTab, ScrollController> scrolls;

  const at = Offset(200, 300);
  const frame = Duration(milliseconds: 16);

  /// The Home buttons switch to [target]; the others record their presses.
  Future<ProviderContainer> pumpShell(
    WidgetTester tester, {
    ShellTab target = ShellTab.planner,
  }) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    pressed = [];
    scrolls = {for (final tab in ShellTab.values) tab: ScrollController()};
    for (final controller in scrolls.values) {
      addTearDown(controller.dispose);
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUidProvider.overrideWithValue('u1'),
          shellDestinationsProvider.overrideWith(
            (ref) => [
              for (final tab in ShellTab.values)
                ShellDestination(
                  tab: tab,
                  label: tab.name,
                  icon: Icons.circle_outlined,
                  selectedIcon: Icons.circle,
                  builder: (_) => Scaffold(
                    body: ListView.builder(
                      controller: scrolls[tab],
                      itemExtent: 80,
                      itemCount: 60,
                      itemBuilder: (_, i) => InkWell(
                        onTap: () {
                          pressed.add('${tab.name} tap');
                          if (tab == ShellTab.home) {
                            ref.read(shellTabProvider.notifier).select(target);
                          }
                        },
                        // Row 4 is a plain button without a long press.
                        onLongPress: i == 4
                            ? null
                            : () => pressed.add('${tab.name} long'),
                        child: Text('${tab.name} $i'),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
        child: const MaterialApp(home: AppShell()),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(AppShell)));
  }

  group('a double tap that switches the tab', () {
    for (final target in ShellTab.values.skip(1)) {
      testWidgets('presses nothing on ${target.name}', (tester) async {
        for (final gap in const [0, 20, 50, 150, 280]) {
          final container = await pumpShell(tester, target: target);
          await tester.tapAt(at);
          await tester.pump(Duration(milliseconds: gap));
          // Fingers never land twice on exactly the same point.
          await tester.tapAt(at + const Offset(12, -9));
          await tester.pumpAndSettle();
          expect(container.read(shellTabProvider), target);
          expect(
            pressed.where((p) => p.startsWith(target.name)),
            isEmpty,
            reason: '$gap ms',
          );
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    testWidgets('presses nothing when the second finger is down before the new '
        'tab is drawn', (tester) async {
      await pumpShell(tester);
      await tester.tapAt(at);
      final second = await tester.startGesture(at);
      await tester.pump(const Duration(milliseconds: 50));
      await second.up();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(pressed.where((p) => p.startsWith('planner')), isEmpty);
    });

    testWidgets('presses nothing when the finger drifts within the touch slop '
        'of the phone', (tester) async {
      tester.view.gestureSettings = const GestureSettings(
        physicalTouchSlop: 30,
      );
      await pumpShell(tester);
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 100));
      final second = await tester.startGesture(at);
      await second.moveBy(const Offset(22, 0));
      await second.up();
      await tester.pumpAndSettle();
      expect(pressed, ['home tap']);
    });

    testWidgets('and goes on as a triple or quadruple tap presses nothing', (
      tester,
    ) async {
      await pumpShell(tester);
      for (var i = 0; i < 4; i++) {
        await tester.tapAt(at);
        await tester.pump(const Duration(milliseconds: 150));
      }
      await tester.pumpAndSettle();
      expect(pressed, ['home tap']);
    });
  });

  group('right after a shortcut switched the tab', () {
    Future<void> switchTab(WidgetTester tester) async {
      await pumpShell(tester);
      await tester.tapAt(at);
      await tester.pump(frame);
      pressed.clear();
    }

    testWidgets('a drag from the same point scrolls', (tester) async {
      await switchTab(tester);
      await tester.dragFrom(at, const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(scrolls[ShellTab.planner]!.offset, greaterThan(150));
      expect(pressed, isEmpty);
    });

    testWidgets('a fling from the same point scrolls', (tester) async {
      await switchTab(tester);
      await tester.flingFrom(at, const Offset(0, -200), 1500);
      await tester.pumpAndSettle();
      expect(scrolls[ShellTab.planner]!.offset, greaterThan(200));
      expect(pressed, isEmpty);
    });

    testWidgets('a long press at the same point works', (tester) async {
      await switchTab(tester);
      await tester.longPressAt(at);
      await tester.pumpAndSettle();
      expect(pressed, ['planner long']);
    });

    testWidgets('a tap somewhere else works', (tester) async {
      await switchTab(tester);
      await tester.tapAt(at + const Offset(0, 160));
      await tester.pumpAndSettle();
      expect(pressed, ['planner tap']);
    });

    testWidgets('a screen reader action works', (tester) async {
      final handle = tester.ensureSemantics();
      await switchTab(tester);
      tester.semantics.tap(find.semantics.byLabel('planner 3'));
      await tester.pumpAndSettle();
      expect(pressed, ['planner tap']);
      handle.dispose();
    });

    testWidgets('a tap at the same point works after the double-tap time', (
      tester,
    ) async {
      await switchTab(tester);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(pressed, ['planner tap']);
    });

    testWidgets('a second finger still scrolls', (tester) async {
      await switchTab(tester);
      final first = await tester.startGesture(at);
      final second = await tester.startGesture(at + const Offset(60, 0));
      await first.up();
      for (var i = 0; i < 20; i++) {
        await second.moveBy(const Offset(0, -10));
        await tester.pump(frame);
      }
      await second.up();
      await tester.pumpAndSettle();
      expect(scrolls[ShellTab.planner]!.offset, greaterThan(150));
    });

    testWidgets('a tap after a quick swipe works', (tester) async {
      await switchTab(tester);
      final swipe = await tester.startGesture(at);
      await swipe.moveBy(const Offset(60, 0));
      await swipe.up();
      await tester.pump(frame);
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(pressed, ['planner tap']);
    });

    testWidgets('a button held down and released works', (tester) async {
      await switchTab(tester);
      final finger = await tester.startGesture(const Offset(200, 380));
      await tester.pump(const Duration(milliseconds: 900));
      await finger.up();
      await tester.pumpAndSettle();
      expect(pressed, ['planner tap']);
    });

    testWidgets('Back returns to Home, and Home takes the next tap', (
      tester,
    ) async {
      final container = await pumpShell(tester);
      await tester.tapAt(at);
      await tester.pump(frame);
      await tester.binding.handlePopRoute();
      await tester.pump(frame);
      expect(container.read(shellTabProvider), ShellTab.home);
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(pressed, ['home tap', 'home tap']);
      expect(container.read(shellTabProvider), ShellTab.planner);
    });
  });

  testWidgets('a tap right after the bottom bar switched the tab works', (
    tester,
  ) async {
    await pumpShell(tester);
    for (final tab in [ShellTab.tasks, ShellTab.calendar, ShellTab.courses]) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(tab.name),
        ),
      );
      await tester.pump(frame);
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(pressed, ['${tab.name} tap']);
      pressed.clear();
    }
  });

  testWidgets('a double tap inside one tab counts twice', (tester) async {
    final container = await pumpShell(tester);
    container.read(shellTabProvider.notifier).select(ShellTab.tasks);
    await tester.pump(frame);
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(pressed, ['tasks tap', 'tasks tap']);
  });
}
