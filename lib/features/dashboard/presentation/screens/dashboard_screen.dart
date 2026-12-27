import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../calendar/domain/calendar_events.dart' show shortDateLabel;
import '../../../calendar/presentation/screens/class_form_screen.dart';
import '../../../calendar/presentation/screens/study_availability_screen.dart';
import '../../../calendar/presentation/widgets/calendar_event_views.dart'
    show shortWeekday;
import '../../../calendar/providers/calendar_providers.dart';
import '../../../courses/presentation/screens/add_edit_course_screen.dart';
import '../../../planner/presentation/screens/session_details_screen.dart';
import '../../../profile/presentation/widgets/profile_button.dart';
import '../../../statistics/presentation/screens/statistics_screen.dart';
import '../../../tasks/presentation/screens/add_edit_task_screen.dart';
import '../../../tasks/presentation/screens/task_details_screen.dart';
import '../../providers/dashboard_providers.dart';
import '../widgets/dashboard_sections.dart';
import '../widgets/dashboard_setup_card.dart';

/// S05 Home: what matters today, and shortcuts to the screens that own it
/// (SF-033). It only reads; every change is made on the screen it opens.
///
/// The app shell supplies the callbacks that switch tabs or open the scanner,
/// because features never import `lib/app`.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({
    super.key,
    required this.onOpenTasks,
    required this.onOpenCalendar,
    required this.onOpenPlanner,
    required this.onScanTask,
  });

  final VoidCallback onOpenTasks;
  final VoidCallback onOpenCalendar;
  final VoidCallback onOpenPlanner;
  final VoidCallback onScanTask;

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  /// Timers do not run reliably in the background: read the clock again.
  late final _lifecycle = AppLifecycleListener(
    onResume: () => refreshDashboardTime(ref),
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<T?> _open<T>(Widget screen) =>
      Navigator.of(context)
          .push<T>(MaterialPageRoute<T>(builder: (_) => screen));

  void _openStatistics() => _open<void>(const StatisticsScreen());

  Future<void> _addTask(String timeZone) async {
    final saved = await _open<bool>(AddEditTaskScreen(timeZoneId: timeZone));
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Task added.')));
    }
  }

  void _openCalendarToday() {
    ref.read(calendarViewProvider.notifier).showToday();
    widget.onOpenCalendar();
  }

  @override
  Widget build(BuildContext context) {
    final header = ref.watch(dashboardHeaderProvider).value;
    // Without the profile zone a deadline cannot be entered or shown.
    final timeZone = ref.watch(calendarTimeZoneProvider).value;
    final addTask = timeZone == null ? null : () => _addTask(timeZone);
    void openTask(String id) {
      if (timeZone != null) {
        _open<void>(TaskDetailsScreen(taskId: id, timeZoneId: timeZone));
      }
    }

    final needsReplan =
        ref.watch(dashboardPlanProvider).value?.needsReplan ?? false;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        // Not a lazy list: a section scrolled away would drop its reads.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(header: header, onStatistics: _openStatistics),
              DashboardSetupCard(
                onAddCourse: () => _open<void>(const AddEditCourseScreen()),
                onAddClass: () => _open<void>(const ClassFormScreen()),
                onSetAvailability: () =>
                    _open<void>(const StudyAvailabilityScreen()),
                onAddTask: addTask,
              ),
              if (needsReplan) DashboardReplanBanner(widget.onOpenPlanner),
              const DashboardTodaySection(),
              _QuickActions(
                onAdd: addTask,
                onScan: widget.onScanTask,
                onPlan: widget.onOpenPlanner,
              ),
              DashboardNextSection(
                onOpenSession: (session) =>
                    _open<void>(SessionDetailsScreen(session: session)),
                onOpenPlanner: widget.onOpenPlanner,
              ),
              DashboardOverdueSection(
                onOpenTask: openTask,
                onOpenTasks: widget.onOpenTasks,
              ),
              DashboardClassesSection(onOpenCalendar: _openCalendarToday),
              DashboardUpcomingSection(
                onOpenTask: openTask,
                onOpenTasks: widget.onOpenTasks,
              ),
              DashboardWeekSection(onOpenStatistics: _openStatistics),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.header, required this.onStatistics});

  /// Null until the profile is loaded, or when it cannot be.
  final DashboardHeader? header;
  final VoidCallback onStatistics;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final h = header;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (h != null)
                Text(
                  '${shortWeekday(h.today)}, ${shortDateLabel(h.today)}',
                  style: textTheme.bodySmall,
                ),
              Semantics(
                header: true,
                child: Text(
                  h == null
                      ? 'Home'
                      : h.firstName.isEmpty
                      ? h.greeting
                      : '${h.greeting}, ${h.firstName}',
                  style: textTheme.headlineSmall,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          key: const Key('dashboardStatistics'),
          tooltip: 'Statistics',
          onPressed: onStatistics,
          icon: const Icon(Icons.bar_chart),
        ),
        const ProfileButton(),
      ],
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.onAdd,
    required this.onScan,
    required this.onPlan,
  });

  final VoidCallback? onAdd;
  final VoidCallback onScan;
  final VoidCallback onPlan;

  @override
  Widget build(BuildContext context) {
    Widget action(String key, IconData icon, String label, VoidCallback? tap) =>
        Expanded(
          child: FilledButton.tonal(
            key: Key(key),
            onPressed: tap,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                horizontal: StudyFlowSpacing.xs,
                vertical: StudyFlowSpacing.md,
              ),
            ),
            child: Column(
              children: [
                Icon(icon),
                const SizedBox(height: StudyFlowSpacing.xs),
                Text(label, textAlign: TextAlign.center),
              ],
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: StudyFlowSpacing.sectionGap),
      child: Row(
        children: [
          action('dashboardAdd', Icons.add, 'Add task', onAdd),
          const SizedBox(width: StudyFlowSpacing.sm),
          action(
            'dashboardScan',
            Icons.document_scanner_outlined,
            'Scan task',
            onScan,
          ),
          const SizedBox(width: StudyFlowSpacing.sm),
          action('dashboardPlan', Icons.auto_awesome_outlined, 'Plan', onPlan),
        ],
      ),
    );
  }
}
