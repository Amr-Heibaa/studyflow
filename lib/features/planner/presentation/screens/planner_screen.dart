import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/models.dart';
import '../../../calendar/domain/timetable.dart' show courseLabel;
import '../../../calendar/presentation/screens/study_availability_screen.dart';
import '../../../calendar/presentation/widgets/calendar_event_views.dart';
import '../../../calendar/presentation/widgets/time_range_editor.dart'
    show formatStudyMinutes;
import '../../../profile/presentation/widgets/profile_button.dart';
import '../../providers/planner_providers.dart';
import '../../providers/planner_view_provider.dart';
import '../../providers/replanning_provider.dart';
import '../widgets/planner_widgets.dart';
import 'plan_review_screen.dart';
import 'session_details_screen.dart';

/// S16 Study Planner (SF-025): the accepted plan for seven days from today.
/// Generating only opens a proposal (S17); this plan stays until accepted.
class PlannerScreen extends ConsumerStatefulWidget {
  const PlannerScreen({super.key});

  @override
  ConsumerState<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends ConsumerState<PlannerScreen> {
  LocalDate? _selected;

  /// Coming back to the app may be on another day: read the clock again.
  late final _lifecycle = AppLifecycleListener(
    onResume: () {
      ref.invalidate(plannerViewProvider);
      ref.read(adaptiveReplanProvider.notifier).retryFailed();
    },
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

  void _open(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  /// Opens the waiting proposal, or a new one. New sessions start only minutes
  /// after generation (D-048), so an older proposal is made again.
  void _review() {
    final waiting = ref.read(plannerProposalProvider).value;
    final now = ref.read(plannerClockProvider).now();
    if (waiting == null ||
        now.difference(waiting.generatedAt) > const Duration(minutes: 1)) {
      ref.read(plannerProposalProvider.notifier).generate();
    }
    _open(const PlanReviewScreen());
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the proposal alive while S17 opens.
    ref.listen(plannerProposalProvider, (_, _) {});
    ref.listen(adaptiveReplanProvider, (_, _) {});
    return Scaffold(
      appBar: AppBar(
        title: const Text('Study planner'),
        actions: [
          IconButton(
            tooltip: 'Study availability',
            icon: const Icon(Icons.schedule_outlined),
            onPressed: () => _open(const StudyAvailabilityScreen()),
          ),
          const ProfileButton(),
        ],
      ),
      body: ref
          .watch(plannerViewProvider)
          .when(
            loading: () => const LoadingView(label: 'Loading your plan…'),
            error: (_, _) => ErrorView(
              message: 'Could not load your plan.',
              onRetry: () => retryPlannerView(ref),
            ),
            data: _body,
          ),
    );
  }

  Widget _body(PlannerView view) {
    final textTheme = Theme.of(context).textTheme;
    final days = view.days;
    final day = days.contains(_selected) ? _selected! : view.today;
    final sessions = view.sessionsOn(day);
    final isReady =
        view.needsReplan && ref.watch(plannerProposalProvider).value != null;
    final nextStep = isReady
        ? 'A new plan is ready. This plan stays until you accept it.'
        : 'Generate a new plan to update it.';
    return ListView(
      padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
      children: [
        Text(
          'Rolling 7 days · ${shortDateLabel(days.first)} – '
          '${shortDateLabel(days.last)}',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        if (view.isOutOfDate)
          PlannerBanner(
            'Your tasks or schedule changed after this plan was made. '
            '$nextStep',
          )
        else if (view.needsReplan)
          PlannerBanner('You missed a study session. $nextStep'),
        Row(
          children: [
            for (final d in days)
              Expanded(
                child: _DayButton(
                  date: d,
                  minutes: _minutes(view.activeSessionsOn(d)),
                  isSelected: d == day,
                  onTap: () => setState(() => _selected = d),
                ),
              ),
          ],
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        _DaySummary(view: view, day: day),
        const SizedBox(height: StudyFlowSpacing.md),
        for (final reason in view.setup.missing)
          PlannerBanner('$reason to generate a plan.'),
        if (view.setup.canGeneratePlan)
          FilledButton.icon(
            key: const Key('plannerGenerate'),
            onPressed: _review,
            icon: const Icon(Icons.auto_awesome_outlined),
            label: Text(isReady ? 'Review new plan' : 'Generate plan'),
          )
        else
          FilledButton.icon(
            key: const Key('plannerSetAvailability'),
            onPressed: () => _open(const StudyAvailabilityScreen()),
            icon: const Icon(Icons.schedule_outlined),
            label: const Text('Set study availability'),
          ),
        const SizedBox(height: StudyFlowSpacing.md),
        if (sessions.isEmpty)
          SizedBox(
            height: 220,
            child: EmptyStateView(
              icon: Icons.event_available_outlined,
              title: 'No sessions on this day',
              message:
                  view.tasks.values.any(
                    (t) => t.status != AcademicTaskStatus.completed,
                  )
                  ? 'Generate a plan to fill your free time with study '
                        'sessions.'
                  : 'Add a task with a deadline, then generate a plan.',
            ),
          ),
        for (final s in sessions) _tile(view, s),
      ],
    );
  }

  Widget _tile(PlannerView view, StudySession s) {
    final course = view.courses[s.courseId];
    final conflict = ref.watch(invalidSessionsProvider).value?[s.id];
    return PlannerSessionTile(
      key: Key('plannerSession-${s.id}'),
      course: course,
      title: view.taskTitle(s.taskId),
      lines: [
        slotTimeLabel(view.localSlot(s)),
        '${course == null ? '' : '${courseLabel(course)} · '}'
            '${formatStudyMinutes(s.plannedMinutes)}',
        ?conflict,
      ],
      badge: conflict == null ? sessionStatusLabel(view, s) : 'Conflict',
      onTap: () => _open(SessionDetailsScreen(session: s)),
    );
  }
}

int _minutes(Iterable<StudySession> sessions) =>
    sessions.fold(0, (sum, s) => sum + s.plannedMinutes);

class _DayButton extends StatelessWidget {
  const _DayButton({
    required this.date,
    required this.minutes,
    required this.isSelected,
    required this.onTap,
  });

  final LocalDate date;
  final int minutes;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final color = isSelected ? scheme.onPrimaryContainer : scheme.onSurface;
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${fullDateLabel(date)}, $minutes minutes planned',
      excludeSemantics: true,
      child: InkWell(
        key: Key('plannerDay-${date.toIsoString()}'),
        borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: StudyFlowSpacing.sm),
          decoration: BoxDecoration(
            color: isSelected ? scheme.primaryContainer : null,
            borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
          ),
          child: Column(
            children: [
              Text(
                shortWeekday(date),
                style: textTheme.labelSmall?.copyWith(color: color),
              ),
              Text(
                '${date.day}',
                style: textTheme.titleMedium?.copyWith(color: color),
              ),
              Text(
                minutes == 0 ? '–' : '${minutes}m',
                style: textTheme.labelSmall?.copyWith(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DaySummary extends StatelessWidget {
  const _DaySummary({required this.view, required this.day});

  final PlannerView view;
  final LocalDate day;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final sessions = view.activeSessionsOn(day);
    final planned = _minutes(sessions);
    final done = _minutes(
      sessions.where((s) => s.status == SessionStatus.completed),
    );
    Widget value(String text, String label) => Expanded(
      child: Column(
        children: [
          Text(text, style: textTheme.titleMedium),
          Text(label, style: textTheme.bodySmall),
        ],
      ),
    );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(fullDateLabel(day), style: textTheme.titleMedium),
            Text(
              'Daily limit ${formatStudyMinutes(view.dailyLimitMinutes)}',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: StudyFlowSpacing.md),
            Row(
              children: [
                value(formatStudyMinutes(planned), 'planned'),
                value(formatStudyMinutes(done), 'completed'),
                value('${sessions.length}', 'sessions'),
              ],
            ),
            const SizedBox(height: StudyFlowSpacing.md),
            LinearProgressIndicator(
              value: (planned / view.dailyLimitMinutes).clamp(0, 1).toDouble(),
              semanticsLabel: 'Planned share of the daily limit',
            ),
          ],
        ),
      ),
    );
  }
}
