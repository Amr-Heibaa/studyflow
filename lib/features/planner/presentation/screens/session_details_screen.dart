import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/utils/account_data.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/models.dart';
import '../../../auth/providers/auth_providers.dart';
import '../../../calendar/presentation/widgets/calendar_event_views.dart';
import '../../../calendar/presentation/widgets/time_range_editor.dart'
    show formatStudyMinutes;
import '../../../study_tracking/presentation/screens/focus_timer_screen.dart';
import '../../../study_tracking/presentation/screens/manual_study_log_screen.dart';
import '../../domain/time_slot.dart';
import '../../providers/planner_providers.dart';
import '../../providers/planner_view_provider.dart';
import '../widgets/planner_widgets.dart';
import 'plan_review_screen.dart';

/// S18 Study Session Details (SF-025), opened from S16, S13 and Home. Moves a
/// future session, opens the focus timer (S21) and the manual log (S22) for
/// this session (SF-028). Both log with `StudyLog.idForSession`, so the
/// session is recorded at most once and becomes completed; S18 then closes,
/// because the session it shows has changed.
class SessionDetailsScreen extends ConsumerStatefulWidget {
  const SessionDetailsScreen({super.key, required this.session});

  final StudySession session;

  @override
  ConsumerState<SessionDetailsScreen> createState() =>
      _SessionDetailsScreenState();
}

class _SessionDetailsScreenState extends ConsumerState<SessionDetailsScreen> {
  /// The move card is open, and the move is being saved.
  bool _isMoving = false;
  bool _isSavingMove = false;

  /// The new day and time.
  LocalDate? _date;
  TimeOfDay? _time;

  /// Why the move was refused.
  String? _moveError;

  /// The unpin is being saved, and its error.
  bool _isSavingUnpin = false;
  String? _unpinError;

  /// Hides the Unpin button when the session starts.
  Timer? _eligibilityTimer;
  DateTime? _eligibilityBoundary;

  /// Opens S21 or S22; closes S18 once the session was logged.
  Future<void> _logWith(Widget screen) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final logged = await navigator.push<bool>(
      MaterialPageRoute<bool>(builder: (_) => screen),
    );
    if (logged != true || !mounted) return;
    // Replaces S22's own message instead of queueing behind it.
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Study time logged for this session.')),
      );
    navigator.pop();
  }

  // Date ranges are stored UTC; a Calendar route may open a session outside
  // the planner's rolling horizon. Read its own day, not the route snapshot.
  PlannerSessionWindow get _sessionWindow {
    final start = widget.session.startAt.toUtc();
    final from = DateTime.utc(start.year, start.month, start.day);
    return (from: from, to: from.add(const Duration(days: 1)));
  }

  @override
  void dispose() {
    _eligibilityTimer?.cancel();
    super.dispose();
  }

  /// Only future pinned sessions can be unpinned.
  bool _canUnpin(StudySession session, DateTime now) =>
      session.isPinned &&
      session.status == SessionStatus.planned &&
      session.startAt.isAfter(now);

  // Expire the action at the start instant even if no Firestore event arrives.
  void _scheduleEligibility(StudySession session, DateTime now) {
    final boundary = _canUnpin(session, now) ? session.startAt : null;
    if (boundary == _eligibilityBoundary) return;
    _eligibilityTimer?.cancel();
    _eligibilityBoundary = boundary;
    if (boundary != null) {
      _eligibilityTimer = Timer(boundary.difference(now), () {
        if (mounted) setState(() => _eligibilityBoundary = null);
      });
    }
  }

  /// Unpins the session. Its time stays the same.
  Future<void> _unpin(StudySession session) async {
    if (_isSavingMove ||
        _isSavingUnpin ||
        ref.read(plannerProposalProvider).isLoading) {
      return;
    }
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    final controller = ref.read(plannerProposalProvider.notifier);
    setState(() {
      _isSavingUnpin = true;
      _unpinError = null;
    });
    final success = await controller.unpinSession(sessionId: session.id);
    if (!mounted || ref.read(currentUidProvider) != uid) return;
    setState(() => _isSavingUnpin = false);
    if (!success) {
      final error = ref.read(plannerProposalProvider).error;
      controller.reject();
      setState(() => _unpinError = plannerErrorMessage(error));
      return;
    }
    // Never generate here. The account-keyed stream reflects the committed pin.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Session unpinned. Scheduled time unchanged.'),
      ),
    );
  }

  /// Opens the move card with the current time.
  void _startMoving(PlannerView view, StudySession session) {
    final start = view.localSlot(session).start;
    final date = LocalDate.fromDateTime(start);
    setState(() {
      _isMoving = true;
      _moveError = null;
      _date = view.days.contains(date) ? date : view.today;
      _time = TimeOfDay(hour: start.hour, minute: start.minute);
    });
  }

  /// Lets the student choose a time.
  Future<void> _pickTime() async {
    final time = await showTimePicker(context: context, initialTime: _time!);
    if (time != null && mounted) setState(() => _time = time);
  }

  /// Saves the new time.
  Future<void> _saveMove(StudySession session) async {
    final date = _date!;
    final start = DateTime.utc(
      date.year,
      date.month,
      date.day,
      _time!.hour,
      _time!.minute,
    );
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(plannerProposalProvider.notifier);
    setState(() => _isSavingMove = true);
    final moved = await controller.moveSession(
      sessionId: session.id,
      newSlot: TimeSlot(
        start,
        start.add(Duration(minutes: session.plannedMinutes)),
      ),
    );
    if (!mounted) return;
    // The move was refused, so show the reason.
    if (!moved) {
      final error = ref.read(plannerProposalProvider).error;
      controller.reject();
      setState(() {
        _isSavingMove = false;
        _moveError = plannerErrorMessage(error);
      });
      return;
    }
    messenger.showSnackBar(const SnackBar(content: Text('Session moved.')));
    // It was pinned before, so suggest a new plan.
    if (session.isPinned) {
      controller.generate();
      navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const PlanReviewScreen()),
      );
    } else {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Buttons do not work while saving.
    final isSaving =
        ref.watch(plannerProposalProvider).isLoading ||
        _isSavingMove ||
        _isSavingUnpin;
    final view = ref.watch(plannerViewProvider);
    final sessions = ref.watch(studySessionsProvider(_sessionWindow));
    // Find the latest version of this session.
    final detail = combineAccountData([view, sessions], () {
      StudySession? session;
      for (final current in sessions.requireValue) {
        if (current.id == widget.session.id) {
          session = current;
          break;
        }
      }
      return (view: view.requireValue, session: session);
    });
    return PopScope(
      // Back does not work while saving.
      canPop: !_isSavingMove && !_isSavingUnpin,
      child: Scaffold(
        appBar: AppBar(title: const Text('Study session')),
        body: detail.when(
          loading: () => const LoadingView(label: 'Loading session…'),
          error: (_, _) => ErrorView(
            message: 'Could not load this session.',
            onRetry: () => retryPlannerView(ref),
          ),
          data: (detail) {
            final session =
                detail.session ?? (_isSavingMove ? widget.session : null);
            if (session == null) {
              return const Center(
                child: Text('This session is no longer available.'),
              );
            }
            return _body(detail.view, session, isSaving);
          },
        ),
      ),
    );
  }

  /// The page: details, messages and buttons.
  Widget _body(PlannerView view, StudySession session, bool isSaving) {
    final now = ref.watch(plannerClockProvider).now().toUtc();
    _scheduleEligibility(session, now);
    final textTheme = Theme.of(context).textTheme;
    final task = view.tasks[session.taskId];
    final course = view.courses[session.courseId];
    final slot = view.localSlot(session);
    // Why the session no longer fits, if there is a problem.
    final conflict = ref.watch(invalidSessionsProvider).value?[session.id];
    // Which buttons to show.
    final canLog =
        session.status == SessionStatus.planned &&
        task != null &&
        task.status != AcademicTaskStatus.completed;
    // The timer is for studying now; a missed session can still be logged by
    // hand (time studied without the timer).
    final canStudy =
        session.status == SessionStatus.planned &&
        !view.isMissed(session) &&
        task != null &&
        task.status != AcademicTaskStatus.completed;

    // The repository refuses to move a session whose work is no longer planned
    // (SFP-38); the banner above says why.
    final canMove =
        view.canMove(session) &&
        task != null &&
        task.status != AcademicTaskStatus.completed &&
        task.courseId == session.courseId &&
        course != null &&
        !course.isArchived;

    // One line: label and value.
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: StudyFlowSpacing.sm),
      child: Row(
        children: [
          Expanded(child: Text(label, style: textTheme.bodySmall)),
          Flexible(
            child: Text(
              value,
              style: textTheme.bodyMedium,
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
      children: [
        Text(view.taskTitle(session.taskId), style: textTheme.titleLarge),
        if (course != null) Text(course.name, style: textTheme.bodyMedium),
        const SizedBox(height: StudyFlowSpacing.md),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
            child: Column(
              children: [
                row('Status', sessionStatusLabel(view, session)),
                row('Pin status', session.isPinned ? 'Pinned' : 'Not pinned'),
                row('Date', fullDateLabel(LocalDate.fromDateTime(slot.start))),
                row('Scheduled', slotTimeLabel(slot)),
                row(
                  'Planned duration',
                  formatStudyMinutes(session.plannedMinutes),
                ),
                if (task != null)
                  row(
                    'Task remaining',
                    formatStudyMinutes(task.remainingMinutes),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        // Messages for the student.
        if (view.isMissed(session))
          const PlannerBanner(
            'This session was missed. Generate a new plan from the Planner to '
            'reschedule the work.',
          ),
        if (conflict != null)
          PlannerBanner('This session no longer fits your schedule. $conflict'),
        // The move card, or the buttons.
        if (_isMoving)
          _moveCard(view, session, isSaving)
        else ...[
          if (_unpinError case final error?)
            Padding(
              padding: const EdgeInsets.only(bottom: StudyFlowSpacing.sm),
              child: Text(
                error,
                key: const Key('unpinError'),
                style: textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          if (_canUnpin(session, now) || _isSavingUnpin) ...[
            const Text(
              'Unpinning lets future plans reschedule this session. '
              'Its scheduled time will not change now.',
            ),
            OutlinedButton.icon(
              key: const Key('sessionUnpin'),
              onPressed: isSaving || !_canUnpin(session, now)
                  ? null
                  : () => _unpin(session),
              icon: const Icon(Icons.push_pin_outlined),
              label: Text(_isSavingUnpin ? 'Unpinning...' : 'Unpin'),
            ),
            const SizedBox(height: StudyFlowSpacing.sm),
          ],
          if (canStudy)
            FilledButton.icon(
              key: const Key('sessionStartTimer'),
              onPressed: isSaving
                  ? null
                  : () => _logWith(
                      FocusTimerScreen(
                        taskId: task.id,
                        courseId: task.courseId,
                        taskTitle: task.title,
                        courseName: view.courses[task.courseId]?.name,
                        targetMinutes: session.plannedMinutes,
                        remainingMinutes: task.remainingMinutes,
                        sessionId: session.id,
                      ),
                    ),
              icon: const Icon(Icons.timer_outlined),
              label: const Text('Start focus timer'),
            ),
          const SizedBox(height: StudyFlowSpacing.sm),
          if (canLog) ...[
            OutlinedButton.icon(
              key: const Key('sessionLogManually'),
              onPressed: isSaving
                  ? null
                  : () => _logWith(
                      ManualStudyLogScreen(
                        initialCourseId: task.courseId,
                        initialTaskId: task.id,
                        initialMinutes: session.plannedMinutes,
                        sessionId: session.id,
                      ),
                    ),
              icon: const Icon(Icons.edit_note_outlined),
              label: const Text('Log time manually'),
            ),
            const SizedBox(height: StudyFlowSpacing.sm),
          ],
          if (canMove)
            OutlinedButton.icon(
              key: const Key('sessionMove'),
              onPressed: isSaving ? null : () => _startMoving(view, session),
              icon: const Icon(Icons.edit_calendar_outlined),
              label: const Text('Reschedule'),
            ),
        ],
      ],
    );
  }

  /// The card to choose a new day and time.
  Widget _moveCard(PlannerView view, StudySession session, bool isSaving) {
    final textTheme = Theme.of(context).textTheme;
    final error = _moveError;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Reschedule', style: textTheme.titleMedium),
            const SizedBox(height: StudyFlowSpacing.sm),
            Wrap(
              spacing: StudyFlowSpacing.sm,
              children: [
                // The day buttons.
                for (final d in view.days)
                  ChoiceChip(
                    key: Key('moveDay-${d.toIsoString()}'),
                    label: Text('${shortWeekday(d)} ${d.day}'),
                    selected: d == _date,
                    onSelected: (_) => setState(() => _date = d),
                  ),
              ],
            ),
            const SizedBox(height: StudyFlowSpacing.sm),
            OutlinedButton.icon(
              key: const Key('moveTime'),
              onPressed: _pickTime,
              icon: const Icon(Icons.schedule_outlined),
              label: Text('Start time ${_time!.format(context)}'),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: StudyFlowSpacing.sm),
                child: Text(
                  error,
                  key: const Key('moveError'),
                  style: textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            const SizedBox(height: StudyFlowSpacing.md),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: isSaving
                        ? null
                        : () => setState(() => _isMoving = false),
                    child: const Text('Cancel'),
                  ),
                ),
                Expanded(
                  child: FilledButton(
                    key: const Key('moveSave'),
                    onPressed: isSaving ? null : () => _saveMove(session),
                    child: const Text('Save new time'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
