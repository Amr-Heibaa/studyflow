import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/providers/auth_providers.dart';
import '../features/calendar/presentation/screens/calendar_screen.dart';
import '../features/courses/presentation/screens/courses_screen.dart';
import '../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../features/planner/presentation/screens/planner_screen.dart';
import '../features/scanner/presentation/scan_task_flow.dart';
import '../features/tasks/presentation/screens/tasks_screen.dart';

/// The five tabs, in order.
enum ShellTab { home, courses, tasks, calendar, planner }

/// One tab: its label, icons and screen.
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

  final WidgetBuilder builder;
}

/// Links each tab to its screen.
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

/// The tab that is open now.
final shellTabProvider = NotifierProvider<ShellTabController, ShellTab>(
  ShellTabController.new,
);

/// Changes the open tab.
class ShellTabController extends Notifier<ShellTab> {
  @override
  ShellTab build() {
    ref.watch(currentUidProvider);
    return ShellTab.home;
  }

  /// Opens a tab.
  void select(ShellTab tab) => state = tab;
}
