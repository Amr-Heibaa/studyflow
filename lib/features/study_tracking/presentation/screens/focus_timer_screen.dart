import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../data/study_log_repository_failure.dart';
import '../../../../models/study_log.dart';
import '../../../tasks/providers/task_providers.dart';
import '../../domain/focus_timer.dart';
import '../../providers/study_tracking_providers.dart';
import '../widgets/exhausted_estimate.dart';
import 'manual_study_log_screen.dart';

/// S21 Focus Timer (SF-022). Counts down [targetMinutes] for one task and
/// logs the focused time only when the student explicitly finishes.
///
/// Reached from S18 (planned session, SF-028); callers pass the task, its course and the planned length.
/// Pops with `true` after a log was stored.
class FocusTimerScreen extends ConsumerStatefulWidget {
  const FocusTimerScreen({
    super.key,
    required this.taskId,
    required this.courseId,
    required this.taskTitle,
    this.courseName,
    required this.targetMinutes,
    this.remainingMinutes,
    this.sessionId,
  }) : assert(targetMinutes > 0, 'targetMinutes must be positive');

  final String taskId;
  final String courseId;
  final String taskTitle;
  final String? courseName;
  final int targetMinutes;

  /// The task's remaining estimate when known, to warn before a finish that
  /// uses it up (the task stays open either way).
  final int? remainingMinutes;

  /// The planned session being studied (SF-028), from S18. Its log uses
  /// `StudyLog.idForSession`, so the session is logged at most once and the
  /// transaction marks it completed. `null` for a standalone timer.
  final String? sessionId;

  @override
  ConsumerState<FocusTimerScreen> createState() => _FocusTimerScreenState();
}

class _FocusTimerScreenState extends ConsumerState<FocusTimerScreen>
    with WidgetsBindingObserver {
  late final FocusTimerTarget _target = FocusTimerTarget(
    taskId: widget.taskId,
    courseId: widget.courseId,
    minutes: widget.targetMinutes,
    sessionId: widget.sessionId,
  );

  /// Repaints the clock once a second while running. Time itself always
  /// comes from the clock, so a missed tick never loses focus time.
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(
      focusTimerControllerProvider(_target),
      (_, next) => _syncTicker(running: next.timer.isRunning),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the background: show the up-to-date time at once.
    if (state == AppLifecycleState.resumed && mounted) setState(() {});
  }

  void _syncTicker({required bool running}) {
    if (running) {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  FocusTimerController get _controller =>
      ref.read(focusTimerControllerProvider(_target).notifier);

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(focusTimerControllerProvider(_target));
    // Keeps the exhausted-estimate "Mark complete" save alive.
    ref.watch(taskControllerProvider);
    final timer = view.timer;
    final now = ref.watch(studyTrackingClockProvider).now();
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;

    return PopScope(
      canPop: !timer.hasUnsavedTime && !view.saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || view.saving) return;
        _controller.pause();
        final discard = await showConfirmDialog(
          context,
          title: 'Leave without saving?',
          message: 'This focus session has not been logged yet. Use Finish to log your time.',
          confirmLabel: 'Discard session',
          cancelLabel: 'Stay',
          destructive: true,
        );
        if (discard && context.mounted) Navigator.of(context).pop(false);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Focus timer')),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
            children: [
              Text(
                widget.taskTitle,
                key: const Key('focusTimerTaskTitle'),
                style: textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              if (widget.courseName case final courseName?) ...[
                const SizedBox(height: StudyFlowSpacing.xs),
                Text(
                  courseName,
                  style: textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: StudyFlowSpacing.xl),
              Center(
                child: SizedBox.square(
                  dimension: 220,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: timer.progressAt(now),
                        strokeWidth: 10,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                      ),
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _formatClock(timer.remainingAt(now)),
                              key: const Key('focusTimerClock'),
                              style: textTheme.displaySmall,
                            ),
                            Text(
                              _statusLabel(timer),
                              key: const Key('focusTimerStatus'),
                              style: textTheme.labelMedium,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: StudyFlowSpacing.lg),
              Text(
                '${timer.elapsedAt(now).inMinutes} of ${widget.targetMinutes} min focused',
                key: const Key('focusTimerProgress'),
                style: textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              if (timer.hasUnsavedTime && timer.targetReachedAt(now)) ...[
                const SizedBox(height: StudyFlowSpacing.sm),
                Text(
                  'Target reached. Finish to log your time.',
                  key: const Key('focusTimerTargetReached'),
                  style: textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: StudyFlowSpacing.xl),
              if (timer.isFinished)
                _CompletedPanel(
                  minutes: view.loggedMinutes,
                  alreadyLogged: view.alreadyLogged,
                )
              else
                _Controls(
                  timer: timer,
                  saving: view.saving,
                  onStart: _controller.start,
                  onPause: _controller.pause,
                  onResume: _controller.resume,
                  onFinish: _finish,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _finish() async {
    final provider = focusTimerControllerProvider(_target);
    final wasRunning = ref.read(provider).timer.isRunning;
    _controller.pause();
    final now = ref.read(studyTrackingClockProvider).now();
    final minutes = loggableMinutes(ref.read(provider).timer.elapsedAt(now));
    if (minutes < 1) {
      _showMessage(
        'Less than a minute focused, so there is nothing to log yet. '
        'Resume, or go back to discard.',
      );
      return;
    }
    if (minutes > StudyLog.maxTimerMinutes) {
      await _offerManualLogForLongTimer(minutes);
      return;
    }
    final estimateNote =
        usesUpEstimate(
          remainingMinutes: widget.remainingMinutes,
          minutes: minutes,
        )
        ? ' This uses up its remaining estimate; mark it complete or raise '
              'the estimate if work is left.'
        : '';
    final confirmed = await showConfirmDialog(
      context,
      title: 'End this session?',
      message:
          'You focused for $minutes min. That time will be logged to this '
          'task. The task will not be marked complete.$estimateNote',
      confirmLabel: 'End & log',
      cancelLabel: 'Keep going',
    );
    if (!mounted) return;
    if (!confirmed) {
      if (wasRunning) _controller.resume();
      return;
    }
    final outcome = await _controller.finish();
    if (!mounted) return;
    switch (outcome) {
      case FocusFinishOutcome.recorded:
        if (usesUpEstimate(
          remainingMinutes: widget.remainingMinutes,
          minutes: minutes,
        )) {
          await offerToCompleteTask(context, ref, taskId: widget.taskId);
        }
      case FocusFinishOutcome.alreadyRecorded:
      case FocusFinishOutcome.busy:
        break;
      case FocusFinishOutcome.tooShort:
        _showMessage('Less than a minute focused, so there is nothing to log.');
      case FocusFinishOutcome.tooLong:
        await _offerManualLogForLongTimer(minutes);
      case FocusFinishOutcome.failed:
        final error = ref.read(focusTimerControllerProvider(_target)).error;
        _showMessage('${studyLogErrorMessage(error)} Try Finish again.');
    }
  }

  /// D-053: one timer log holds at most [StudyLog.maxTimerMinutes]. The
  /// time is never cut down; the student logs what they really studied by
  /// hand, and this timer run is then dropped without a second log.
  Future<void> _offerManualLogForLongTimer(int minutes) async {
    final logByHand = await showConfirmDialog(
      context,
      title: 'Timer ran too long',
      message:
          'This timer shows $minutes min, more than the '
          '${StudyLog.maxTimerMinutes} min (24 hours) one timer log can hold. '
          'Nothing was logged. Log the time you really studied by hand '
          'instead; this timer will then be discarded.',
      confirmLabel: 'Log time manually',
      cancelLabel: 'Not now',
    );
    if (!logByHand || !mounted) return;
    final saved = await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        builder: (_) => ManualStudyLogScreen(
          initialCourseId: widget.courseId,
          initialTaskId: widget.taskId,
          sessionId: widget.sessionId,
        ),
      ),
    );
    if (saved == true && mounted) Navigator.of(context).pop(true);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.timer,
    required this.saving,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onFinish,
  });

  final FocusTimerState timer;
  final bool saving;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    if (timer.isReady) {
      return FilledButton.icon(
        key: const Key('focusTimerStartButton'),
        onPressed: onStart,
        icon: const Icon(Icons.play_arrow),
        label: const Text('Start'),
      );
    }
    return Row(
      children: [
        Expanded(
          child: timer.isRunning
              ? OutlinedButton.icon(
                  key: const Key('focusTimerPauseButton'),
                  onPressed: saving ? null : onPause,
                  icon: const Icon(Icons.pause),
                  label: const Text('Pause'),
                )
              : OutlinedButton.icon(
                  key: const Key('focusTimerResumeButton'),
                  onPressed: saving ? null : onResume,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Resume'),
                ),
        ),
        const SizedBox(width: StudyFlowSpacing.sm),
        Expanded(
          child: FilledButton.icon(
            key: const Key('focusTimerFinishButton'),
            onPressed: saving ? null : onFinish,
            icon: const Icon(Icons.stop),
            label: Text(saving ? 'Saving…' : 'Finish'),
          ),
        ),
      ],
    );
  }
}

class _CompletedPanel extends StatelessWidget {
  const _CompletedPanel({required this.minutes, required this.alreadyLogged});

  /// Minutes this finish stored; `null` when [alreadyLogged].
  final int? minutes;
  final bool alreadyLogged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          alreadyLogged
              ? 'Already logged earlier · no time was added twice'
              : 'Session complete · ${minutes ?? 0} min logged',
          key: const Key('focusTimerCompleteMessage'),
          style: textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: StudyFlowSpacing.xs),
        Text(
          'The task stays open until you mark it complete yourself.',
          style: textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: StudyFlowSpacing.lg),
        FilledButton(
          key: const Key('focusTimerDoneButton'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

String _statusLabel(FocusTimerState timer) => switch (timer.status) {
  FocusTimerStatus.ready => 'Ready',
  FocusTimerStatus.running => 'Focusing',
  FocusTimerStatus.paused => 'Paused',
  FocusTimerStatus.finished => 'Completed',
};

/// `mm:ss`, or `h:mm:ss` from one hour.
String _formatClock(Duration value) {
  String two(int n) => n.toString().padLeft(2, '0');
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60);
  final seconds = value.inSeconds.remainder(60);
  return hours > 0
      ? '$hours:${two(minutes)}:${two(seconds)}'
      : '${two(value.inMinutes)}:${two(seconds)}';
}
