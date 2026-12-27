import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/models.dart';
import '../../../auth/providers/auth_providers.dart';
import '../../../tasks/providers/task_providers.dart';
import '../../domain/study_statistics.dart';
import '../../providers/statistics_providers.dart';

/// S23: current task progress and actual activity in the selected local days.
class StatisticsScreen extends ConsumerStatefulWidget {
  const StatisticsScreen({super.key});

  @override
  ConsumerState<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends ConsumerState<StatisticsScreen>
    with WidgetsBindingObserver {
  StatisticsPeriod _period = StatisticsPeriod.last7Days;
  String? _courseId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(statisticsNowProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(currentUidProvider, (previous, next) {
      if (previous != next) {
        setState(() {
          _courseId = null;
          _period = StatisticsPeriod.last7Days;
        });
      }
    });
    final courses = ref.watch(taskCoursesProvider).value ?? const <Course>[];
    final selected = courses.any((c) => c.id == _courseId) ? _courseId : null;
    final stats = ref.watch(
      studyStatisticsProvider((period: _period, courseId: selected)),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Statistics')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Course'),
                DropdownButton<String>(
                  key: const Key('statisticsCourse'),
                  isExpanded: true,
                  value: selected ?? '',
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('All Courses'),
                    ),
                    for (final course in courses)
                      DropdownMenuItem(
                        value: course.id,
                        child: Text(
                          _courseLabel(course),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) =>
                      setState(() => _courseId = id == '' ? null : id),
                ),
                const Text('Activity period'),
                DropdownButton<StatisticsPeriod>(
                  key: const Key('statisticsPeriod'),
                  isExpanded: true,
                  value: _period,
                  items: const [
                    DropdownMenuItem(
                      value: StatisticsPeriod.last7Days,
                      child: Text('Last 7 Days'),
                    ),
                    DropdownMenuItem(
                      value: StatisticsPeriod.last30Days,
                      child: Text('Last 30 Days'),
                    ),
                  ],
                  onChanged: (period) {
                    if (period != null) setState(() => _period = period);
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: stats.when(
              loading: () => const LoadingView(label: 'Loading statistics.'),
              error: (_, _) => ErrorView(
                message: 'Could not load statistics.',
                onRetry: () => retryStudyStatistics(ref),
              ),
              data: (data) => data.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.bar_chart,
                      title: 'No statistics yet',
                      message: 'No current tasks or activity in the selected course and period.',
                    )
                  : _StatisticsBody(data: data),
            ),
          ),
        ],
      ),
    );
  }
}

String _courseLabel(Course course) =>
    '${course.name}${course.isArchived ? ' (archived)' : ''}';
String _rate(double? value) =>
    value == null ? 'Not available' : '${(value * 100).round()}%';

class _StatisticsBody extends StatelessWidget {
  const _StatisticsBody({required this.data});
  final StudyStatistics data;

  @override
  Widget build(BuildContext context) {
    final maxDay = data.dailyMinutes.values.fold<int>(
      0,
      (a, b) => a > b ? a : b,
    );
    final maxCourse = data.byCourse.values.fold<int>(
      0,
      (a, b) => a > b.studiedMinutes ? a : b.studiedMinutes,
    );
    final names = {
      for (final course in data.courses) course.id: _courseLabel(course),
    };
    return ListView(
      padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
      children: [
        _Section(
          title: 'Current task progress',
          children: [
            _Metric(
              label: 'Completed tasks',
              value: '${data.completedTasks} of ${data.totalTasks}',
              rate: data.completion,
              emptyLabel: 'No tasks yet',
            ),
            _Metric(
              label: 'Overdue tasks',
              value: '${data.overdueTasks} of ${data.totalTasks}',
              rate: data.overdueRate,
              emptyLabel: 'No tasks yet',
            ),
            const Text('Current tasks are independent of the activity period.'),
          ],
        ),
        _Section(
          title: 'Actual study time',
          children: [
            Text(
              '${data.studiedMinutes} min',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Text('From recorded study logs'),
          ],
        ),
        _Section(
          title: 'Accepted plan vs. completed sessions',
          children: [
            _Metric(
              label: 'Completed sessions',
              value: '${data.completedSessions} of ${data.plannedSessions}',
              rate: data.sessionCompletion,
              emptyLabel: 'No accepted sessions in this period',
            ),
            const Text(
              'Cancelled sessions and unaccepted proposals are excluded.',
            ),
          ],
        ),
        _Section(
          title: 'Study time by day',
          children: [
            for (final entry in data.dailyMinutes.entries)
              _Bar(
                label: entry.key.toString(),
                minutes: entry.value,
                max: maxDay,
              ),
          ],
        ),
        _Section(
          title: 'Study time by course',
          children: [
            if (data.byCourse.isEmpty) const Text('No courses in this scope.'),
            for (final entry in data.byCourse.entries) ...[
              _Bar(
                label: names[entry.key] ?? 'Historical course',
                minutes: entry.value.studiedMinutes,
                max: maxCourse,
              ),
              Text(
                entry.value.completion == null
                    ? 'No tasks yet'
                    : 'Tasks completed: ${entry.value.completedTasks} of ${entry.value.totalTasks} (${_rate(entry.value.completion)})',
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(StudyFlowSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          for (final child in children) ...[
            const SizedBox(height: StudyFlowSpacing.sm),
            child,
          ],
        ],
      ),
    ),
  );
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.rate,
    required this.emptyLabel,
  });
  final String label;
  final String value;
  final double? rate;
  final String emptyLabel;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label),
      Text(rate == null ? emptyLabel : '$value (${_rate(rate)})'),
      if (rate != null)
        LinearProgressIndicator(value: rate, semanticsLabel: label),
    ],
  );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.label, required this.minutes, required this.max});
  final String label;
  final int minutes;
  final int max;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('$label: $minutes min'),
      LinearProgressIndicator(
        value: max == 0 ? 0 : minutes / max,
        // A progress bar's semantic value must remain numeric; include the
        // absolute study minutes in its accessible label instead.
        semanticsLabel: '$label, $minutes min',
      ),
    ],
  );
}
