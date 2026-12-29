import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/plan_diff.dart';
import '../../domain/planner_repository.dart';
import '../../providers/planner_providers.dart';
import '../../providers/planner_view_provider.dart';
import '../../providers/replanning_provider.dart';
import '../widgets/planner_widgets.dart';

/// The tabs of the screen.
enum _Tab { changes, current, suggested }

/// The screen where the student accepts or rejects a new plan.
class PlanReviewScreen extends ConsumerStatefulWidget {
  const PlanReviewScreen({super.key});

  @override
  ConsumerState<PlanReviewScreen> createState() => _PlanReviewScreenState();
}

class _PlanReviewScreenState extends ConsumerState<PlanReviewScreen> {
  /// The open tab.
  _Tab _tab = _Tab.changes;

  /// The plan is being saved.
  bool _isAccepting = false;

  /// Saving the plan failed.
  bool _hasAcceptFailed = false;

  @override
  void initState() {
    super.initState();
    // No automatic plans during the review.
    ref.read(adaptiveReplanProvider.notifier).startReview();
  }

  /// Saves the new plan and closes the screen.
  Future<void> _accept() async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isAccepting = true);
    final accepted = await ref.read(plannerProposalProvider.notifier).accept();
    if (!mounted) return;
    setState(() {
      _isAccepting = false;
      _hasAcceptFailed = !accepted;
    });
    if (!accepted) return;
    navigator.pop();
    messenger.showSnackBar(
      const SnackBar(content: Text('New plan accepted. Your history is kept.')),
    );
  }

  /// Closes the screen and keeps the current plan.
  void _reject() {
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Proposal rejected. Your current plan is unchanged.'),
      ),
    );
  }

  /// Makes a new plan after an error.
  void _generateAgain() {
    ref.invalidate(plannerStateOf);
    ref.invalidate(studySessionsOf);
    _hasAcceptFailed = false;
    ref.read(plannerProposalProvider.notifier).generate();
  }

  @override
  Widget build(BuildContext context) {
    final proposal = ref.watch(plannerProposalProvider);
    final view = ref.watch(plannerViewProvider);
    // Keep the automatic replanning running.
    ref.listen(adaptiveReplanProvider, (_, _) {});
    return PopScope(
      // Back does not work while saving.
      canPop: !_isAccepting,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) ref.read(adaptiveReplanProvider.notifier).endReview();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Review proposed plan')),
        body: proposal.when(
          loading: () => const LoadingView(label: 'Working on your plan…'),
          error: (error, _) => ErrorView(
            title: _hasAcceptFailed
                ? 'No plan was accepted'
                : 'Could not generate a plan',
            message: plannerErrorMessage(error),
            retryLabel: 'Generate again',
            onRetry: _generateAgain,
          ),
          data: (proposal) => proposal == null
              ? const SizedBox.shrink()
              : view.when(
                  loading: () => const LoadingView(),
                  error: (_, _) => ErrorView(
                    message: 'Could not load your current plan.',
                    onRetry: () => retryPlannerView(ref),
                  ),
                  data: (view) => _review(view, proposal),
                ),
        ),
        // The Reject and Accept buttons.
        bottomNavigationBar: proposal.value == null || !view.hasValue
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(StudyFlowSpacing.lg),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('planReject'),
                          onPressed: _reject,
                          child: const Text('Reject'),
                        ),
                      ),
                      const SizedBox(width: StudyFlowSpacing.sm),
                      Expanded(
                        child: FilledButton(
                          key: const Key('planAccept'),
                          onPressed: _accept,
                          child: const Text('Accept changes'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  /// The page: numbers, warnings, tabs and sessions.
  Widget _review(PlannerView view, PlanProposal proposal) {
    final textTheme = Theme.of(context).textTheme;
    final result = proposal.result;
    // The future sessions of the current plan.
    final accepted = <AcceptedSlot>[
      for (final s in view.sessions)
        if (view.canMove(s) && !s.startAt.isBefore(proposal.generatedAt))
          (taskId: s.taskId, slot: view.localSlot(s)),
    ];
    // Compare the two plans.
    final changes = diffPlans(accepted, result.sessions);
    // What the open tab shows.
    final shown = switch (_tab) {
      _Tab.changes => [
        for (final c in changes)
          if (c.kind != PlanChangeKind.kept) c,
      ],
      _Tab.current => [
        for (final a in accepted)
          PlanChange(kind: PlanChangeKind.kept, taskId: a.taskId, slot: a.slot),
      ],
      _Tab.suggested => [
        for (final c in changes)
          if (c.kind != PlanChangeKind.removed) c,
      ],
    };

    // One number with its label.
    Widget count(PlanChangeKind kind, String label) => Expanded(
      child: Column(
        children: [
          Text(
            '${changes.where((c) => c.kind == kind).length}',
            key: Key('planCount-${kind.name}'),
            style: textTheme.titleLarge,
          ),
          Text(label, style: textTheme.bodySmall),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
      children: [
        Row(
          children: [
            count(PlanChangeKind.added, 'new'),
            count(PlanChangeKind.moved, 'moved'),
            count(PlanChangeKind.removed, 'freed'),
            count(PlanChangeKind.kept, 'kept'),
          ],
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        // Warnings from the engine.
        for (final warning in result.warnings) PlannerBanner(warning.message),
        // The tabs.
        SegmentedButton<_Tab>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: _Tab.changes, label: Text('Changes')),
            ButtonSegment(value: _Tab.current, label: Text('Current')),
            ButtonSegment(value: _Tab.suggested, label: Text('Suggested')),
          ],
          selected: {_tab},
          onSelectionChanged: (tabs) => setState(() => _tab = tabs.single),
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        if (shown.isEmpty)
          SizedBox(
            height: 200,
            child: EmptyStateView(
              icon: Icons.event_available_outlined,
              title: _tab == _Tab.changes ? 'No changes needed' : 'No sessions',
              message: _tab == _Tab.changes
                  ? 'The proposal matches your current plan.'
                  : 'Nothing is scheduled in this view.',
            ),
          ),
        // The sessions.
        for (final change in shown)
          _tile(view, change, result.explanations[change.taskId]),
        Text(
          'Your current plan stays in place until you accept.',
          style: textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  /// One session with its time, reason and label.
  Widget _tile(PlannerView view, PlanChange change, String? reason) {
    final previous = change.previousSlot;
    return PlannerSessionTile(
      course: view.courses[view.tasks[change.taskId]?.courseId],
      title: view.taskTitle(change.taskId),
      lines: [
        slotLabel(change.slot),
        if (previous != null) 'Was ${slotLabel(previous)}',
        if (change.kind == PlanChangeKind.removed)
          'This time is freed.'
        else if (_tab != _Tab.current && reason != null)
          reason,
      ],
      badge: _tab == _Tab.current
          ? 'Current'
          : switch (change.kind) {
              PlanChangeKind.added => 'New',
              PlanChangeKind.moved => 'Moved',
              PlanChangeKind.removed => 'Freed',
              PlanChangeKind.kept => 'Kept',
            },
    );
  }
}
