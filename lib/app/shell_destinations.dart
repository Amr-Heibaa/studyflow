import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/providers/auth_providers.dart';
import '../features/calendar/presentation/screens/calendar_screen.dart';
import '../features/courses/presentation/screens/courses_screen.dart';
import '../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../features/planner/presentation/screens/planner_screen.dart';
import '../features/scanner/presentation/scan_task_flow.dart';
import '../features/tasks/presentation/screens/tasks_screen.dart';

/// The five persistent bottom tabs, in display order (UI_UX_DESIGN.md).
enum ShellTab { home, courses, tasks, calendar, planner }

/// One bottom-navigation destination: its label, icons and root screen.
@immutable
class ShellDestination {
  const ShellDestination({
    required this.tab,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
  });

  final ShellTab tab;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// Builds the tab's root screen. Each root screen owns its own `Scaffold`
  /// (app bar, FAB) but **not** a bottom navigation bar.
  final WidgetBuilder builder;
}

/// Registry of the tab root screens (SF-007 integration point).
///
/// **How a feature owner plugs in a tab screen** (one-line change, in the PR
/// that delivers the screen):
/// replace the `builder` of your tab below with your screen, e.g.
/// `builder: (_) => const CoursesScreen()` for SF-011. Keep labels, icons and
/// order unchanged (they follow the approved design). Secondary screens are
/// pushed with `Navigator.of(context).push(...)` from your tab — do not add
/// them here. Tests may override this provider with fake screens.
final shellDestinationsProvider = Provider<List<ShellDestination>>((ref) {
  void select(ShellTab tab) => ref.read(shellTabProvider.notifier).select(tab);
  return [
    ShellDestination(
      tab: ShellTab.home,
      label: 'Home',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home,
      builder: (context) => DashboardScreen(
        onOpenTasks: () => select(ShellTab.tasks),
        onOpenCalendar: () => select(ShellTab.calendar),
        onOpenPlanner: () => select(ShellTab.planner),
        onScanTask: () => openTaskScanner(context),
      ),
    ),
    ShellDestination(
      tab: ShellTab.courses,
      label: 'Courses',
      icon: Icons.menu_book_outlined,
      selectedIcon: Icons.menu_book,
      builder: (_) => const CoursesScreen(),
    ),
    ShellDestination(
      tab: ShellTab.tasks,
      label: 'Tasks',
      icon: Icons.checklist_outlined,
      selectedIcon: Icons.checklist,
      builder: (context) =>
          TasksScreen(onScanTask: () => openTaskScanner(context)),
    ),
    ShellDestination(
      tab: ShellTab.calendar,
      label: 'Calendar',
      icon: Icons.calendar_month_outlined,
      selectedIcon: Icons.calendar_month,
      builder: (_) => const CalendarScreen(),
    ),
    ShellDestination(
      tab: ShellTab.planner,
      label: 'Planner',
      icon: Icons.auto_awesome_outlined,
      selectedIcon: Icons.auto_awesome,
      builder: (_) => const PlannerScreen(),
    ),
  ];
});

/// Currently selected tab. Other features may switch tabs, e.g. a dashboard
/// shortcut: `ref.read(shellTabProvider.notifier).select(ShellTab.tasks)`.
final shellTabProvider = NotifierProvider<ShellTabController, ShellTab>(
  ShellTabController.new,
);

class ShellTabController extends Notifier<ShellTab> {
  @override
  ShellTab build() {
    // User-scoped (SF-009): a different account always starts on Home.
    ref.watch(currentUidProvider);
    return ShellTab.home;
  }

  void select(ShellTab tab) => state = tab;
}
