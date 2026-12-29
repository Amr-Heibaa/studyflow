import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_colors.dart';
import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../models/models.dart';
import '../../../calendar/domain/calendar_events.dart'
    show formatClock, shortDateLabel;
import '../../../calendar/domain/timetable.dart';
import '../../../calendar/presentation/widgets/calendar_event_views.dart'
    show shortWeekday;
import '../../../calendar/presentation/widgets/time_range_editor.dart'
    show formatStudyMinutes;
import '../../../courses/presentation/widgets/course_color_contrast.dart';
import '../../../planner/presentation/widgets/planner_widgets.dart'
    show slotTimeLabel;
import '../../../statistics/domain/study_statistics.dart';
import '../../../statistics/providers/statistics_providers.dart';
import '../../domain/dashboard.dart';
import '../../providers/dashboard_providers.dart';

const _maxTasks = 4;

/// Writes a date as today, tomorrow or a short date.
String _dayLabel(LocalDate date, LocalDate today) => date == today
    ? 'Today'
    : date == today.addDays(1)
    ? 'Tomorrow'
    : '${shortWeekday(date)}, ${shortDateLabel(date)}';

/// A titled card on Home.
class _Section extends StatelessWidget {
  const _Section({
    required this.name,
    required this.title,
    required this.child,
    this.isUrgent = false,
    this.link,
    this.onLink,
  });

  final String name;
  final String title;
  final bool isUrgent;
  final String? link;
  final VoidCallback? onLink;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      key: Key('dashboard$name'),
      padding: const EdgeInsets.only(top: StudyFlowSpacing.sectionGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: kStudyFlowMinTapTarget,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: isUrgent ? theme.colorScheme.error : null,
                      ),
                    ),
                  ),
                ),
                if (link case final label?)
                  Flexible(
                    child: TextButton(
                      key: Key('dashboard${name}Link'),
                      onPressed: onLink,
                      child: Text(label, textAlign: TextAlign.end),
                    ),
                  ),
              ],
            ),
          ),
          Card(clipBehavior: Clip.antiAlias, child: child),
        ],
      ),
    );
  }
}

/// Shows loading, an error or the data.
class _SectionBody<T> extends StatelessWidget {
  const _SectionBody({
    required this.name,
    required this.value,
    required this.error,
    required this.onRetry,
    required this.data,
  });

  final String name;
  final AsyncValue<T> value;
  final String error;
  final VoidCallback onRetry;
  final Widget Function(T data) data;

  @override
  Widget build(BuildContext context) => value.when(
    data: data,
    loading: () => const _Message('Loading…'),
    error: (_, _) => _Message(
      error,
      icon: Icons.error_outline,
      action: TextButton.icon(
        key: Key('dashboard${name}Retry'),
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: const Text('Try again'),
      ),
    ),
  );
}

/// A short text inside a card.
class _Message extends StatelessWidget {
  const _Message(this.text, {this.icon, this.action});

  final String text;
  final IconData? icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, color: theme.colorScheme.error),
                const SizedBox(width: StudyFlowSpacing.sm),
              ],
              Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
            ],
          ),
          ?action,
        ],
      ),
    );
  }
}

/// A small coloured label.
class _Pill extends StatelessWidget {
  const _Pill(this.label, {required this.background, required this.foreground});

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: StudyFlowSpacing.sm,
      vertical: StudyFlowSpacing.xs,
    ),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(StudyFlowRadius.small),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: foreground),
    ),
  );
}

/// A dot in the course colour.
class _CourseDot extends StatelessWidget {
  const _CourseDot(this.course);

  final Course course;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 6,
    backgroundColor: courseColorFromHex(course.color),
  );
}

/// Tells the student the plan needs an update.
class DashboardReplanBanner extends StatelessWidget {
  const DashboardReplanBanner(this.onOpenPlanner, {super.key});

  final VoidCallback onOpenPlanner;

  @override
  Widget build(BuildContext context) {
    final colors = context.studyFlowColors;
    return Padding(
      padding: const EdgeInsets.only(top: StudyFlowSpacing.sectionGap),
      child: Material(
        color: colors.warningTint,
        borderRadius: BorderRadius.circular(StudyFlowRadius.card),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          key: const Key('dashboardReplan'),
          iconColor: colors.onWarningTint,
          textColor: colors.onWarningTint,
          leading: const Icon(Icons.warning_amber),
          title: const Text('Your study plan needs an update'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onOpenPlanner,
        ),
      ),
    );
  }
}

/// Today's study progress.
class DashboardTodaySection extends ConsumerWidget {
  const DashboardTodaySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    return _Section(
      name: 'Today',
      title: 'Today',
      child: _SectionBody(
        name: 'Today',
        value: ref.watch(
          studyStatisticsProvider((
            period: StatisticsPeriod.today,
            courseId: null,
          )),
        ),
        error: "Could not load today's progress.",
        onRetry: () => retryStudyStatistics(ref),
        data: (stats) => Padding(
          padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (stats.sessionCompletion case final rate?) ...[
                Text(
                  '${(rate * 100).round()}%',
                  style: textTheme.headlineSmall,
                ),
                const SizedBox(height: StudyFlowSpacing.sm),
                ExcludeSemantics(child: LinearProgressIndicator(value: rate)),
                const SizedBox(height: StudyFlowSpacing.sm),
              ],
              Text(
                stats.plannedSessions == 0
                    ? 'No sessions planned today'
                    : '${stats.completedSessions} of '
                          '${stats.plannedSessions} sessions completed',
              ),
              Text(
                '${formatStudyMinutes(stats.studiedMinutes)} studied',
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The next study session.
class DashboardNextSection extends ConsumerWidget {
  const DashboardNextSection({
    super.key,
    required this.onOpenSession,
    required this.onOpenPlanner,
  });

  final ValueChanged<StudySession> onOpenSession;
  final VoidCallback onOpenPlanner;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Section(
    name: 'Next',
    title: 'Next session',
    child: _SectionBody(
      name: 'Next',
      value: ref.watch(dashboardPlanProvider),
      error: 'Could not load your plan.',
      onRetry: () => retryDashboardPlan(ref),
      data: (plan) => switch (plan.next) {
        final next? => _session(context, next),
        null => _Message(
          plan.hasPlan
              ? 'No upcoming sessions in your plan.'
              : 'No study plan yet. The planner makes one from your tasks and '
                    'free time.',
          action: TextButton(
            onPressed: onOpenPlanner,
            child: const Text('Open planner'),
          ),
        ),
      },
    ),
  );

  /// Shows the session details.
  Widget _session(BuildContext context, DashboardSession next) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = context.studyFlowColors;
    final day = LocalDate.fromDateTime(next.slot.start);
    return Padding(
      padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: StudyFlowSpacing.sm,
            runSpacing: StudyFlowSpacing.xs,
            children: [
              _Pill(
                next.isRunning ? 'Now' : _dayLabel(day, next.today),
                background: scheme.primaryContainer,
                foreground: scheme.onPrimaryContainer,
              ),
              if (next.conflict != null)
                _Pill(
                  'Conflict',
                  background: colors.urgentTint,
                  foreground: colors.onUrgentTint,
                ),
            ],
          ),
          const SizedBox(height: StudyFlowSpacing.sm),
          Text(
            next.task.title,
            style: theme.textTheme.titleMedium,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            courseLabel(next.course),
            style: theme.textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(slotTimeLabel(next.slot), style: theme.textTheme.bodySmall),
          if (next.conflict case final reason?)
            Text(
              reason,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          const SizedBox(height: StudyFlowSpacing.md),
          FilledButton(
            key: const Key('dashboardOpenSession'),
            onPressed: () => onOpenSession(next.session),
            child: const Text('Open session'),
          ),
        ],
      ),
    );
  }
}

/// The overdue tasks.
class DashboardOverdueSection extends ConsumerWidget {
  const DashboardOverdueSection({
    super.key,
    required this.onOpenTask,
    required this.onOpenTasks,
  });

  final ValueChanged<String> onOpenTask;
  final VoidCallback onOpenTasks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deadlines = ref.watch(dashboardDeadlinesProvider).value;
    if (deadlines == null || deadlines.overdue.isEmpty) {
      return const SizedBox.shrink();
    }
    return _Section(
      name: 'Overdue',
      title: 'Overdue (${deadlines.overdue.length})',
      isUrgent: true,
      link: 'All tasks',
      onLink: onOpenTasks,
      child: _TaskRows(deadlines.overdue, deadlines.today, onOpenTask),
    );
  }
}

/// Today's classes.
class DashboardClassesSection extends ConsumerWidget {
  const DashboardClassesSection({super.key, required this.onOpenCalendar});

  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Section(
    name: 'Classes',
    title: "Today's classes",
    link: 'Calendar',
    onLink: onOpenCalendar,
    child: _SectionBody(
      name: 'Classes',
      value: ref.watch(dashboardClassesProvider),
      error: "Could not load today's classes.",
      onRetry: () => retryDashboardClasses(ref),
      data: (classes) => classes.today.isEmpty
          ? _Message(
              classes.hasTimetable
                  ? 'No classes today. A good day for deep study.'
                  : 'No classes in your timetable yet.',
            )
          : Column(
              children: [for (final item in classes.today) _row(context, item)],
            ),
    ),
  );

  /// Shows one class.
  Widget _row(BuildContext context, CourseClass item) {
    final c = item.timetableClass;
    return ListTile(
      key: Key('class-${c.id}'),
      leading: _CourseDot(item.course),
      minLeadingWidth: 12,
      title: Text(
        item.course.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          '${formatClock(c.startMinute)}–${formatClock(c.endMinute)}',
          [classTypeLabel(c.type), ?c.location].join(' · '),
        ].join('\n'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

/// The next deadlines.
class DashboardUpcomingSection extends ConsumerWidget {
  const DashboardUpcomingSection({
    super.key,
    required this.onOpenTask,
    required this.onOpenTasks,
  });

  final ValueChanged<String> onOpenTask;
  final VoidCallback onOpenTasks;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Section(
    name: 'Upcoming',
    title: 'Upcoming deadlines',
    link: 'All tasks',
    onLink: onOpenTasks,
    child: _SectionBody(
      name: 'Upcoming',
      value: ref.watch(dashboardDeadlinesProvider),
      error: 'Could not load your deadlines.',
      onRetry: () => retryDashboardDeadlines(ref),
      data: (deadlines) => deadlines.upcoming.isEmpty
          ? _Message(
              deadlines.overdue.isEmpty
                  ? "You're all caught up. Add a task or scan an announcement."
                  : 'No other deadlines ahead.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    StudyFlowSpacing.cardPadding,
                    StudyFlowSpacing.md,
                    StudyFlowSpacing.cardPadding,
                    0,
                  ),
                  child: Text(switch (deadlines.dueToday) {
                    0 => 'Nothing else due today',
                    1 => '1 task due later today',
                    final count => '$count tasks due later today',
                  }, style: Theme.of(context).textTheme.bodySmall),
                ),
                _TaskRows(deadlines.upcoming, deadlines.today, onOpenTask),
              ],
            ),
    ),
  );
}

/// A short list of tasks.
class _TaskRows extends StatelessWidget {
  const _TaskRows(this.items, this.today, this.onOpenTask);

  final List<CourseTask> items;
  final LocalDate today;
  final ValueChanged<String> onOpenTask;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final item in items.take(_maxTasks))
        ListTile(
          key: Key('task-${item.task.id}'),
          leading: _CourseDot(item.course),
          minLeadingWidth: 12,
          title: Text(
            item.task.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${courseLabel(item.course)}\n'
            '${_dayLabel(LocalDate.fromDateTime(item.due), today)} · '
            '${formatClock(item.due.hour * 60 + item.due.minute)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => onOpenTask(item.task.id),
        ),
    ],
  );
}

/// A summary of the last 7 days.
class DashboardWeekSection extends ConsumerWidget {
  const DashboardWeekSection({super.key, required this.onOpenStatistics});

  final VoidCallback onOpenStatistics;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Section(
    name: 'Week',
    title: 'Last 7 days',
    link: 'Statistics',
    onLink: onOpenStatistics,
    child: _SectionBody(
      name: 'Week',
      value: ref.watch(
        studyStatisticsProvider((
          period: StatisticsPeriod.last7Days,
          courseId: null,
        )),
      ),
      error: 'Could not load your statistics.',
      onRetry: () => retryStudyStatistics(ref),
      data: (stats) => stats.isEmpty
          ? const _Message(
              'No activity yet. Your study time and finished work appear here.',
            )
          : Padding(
              padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${formatStudyMinutes(stats.studiedMinutes)} studied'),
                  Text(
                    stats.plannedSessions == 0
                        ? 'No sessions planned'
                        : '${stats.completedSessions} of '
                              '${stats.plannedSessions} sessions completed',
                  ),
                  Text(
                    '${stats.completedTasks} of ${stats.totalTasks} tasks '
                    'completed in total',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
    ),
  );
}
