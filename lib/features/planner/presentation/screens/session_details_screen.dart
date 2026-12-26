import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/models.dart';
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

/// S18 Study Session Details (SF-025), opened from S16 and S13. Moves a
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
  bool _isMoving = false;
  bool _isSavingMove = false; // Back waits until the save has finished.
  LocalDate? _date;
  TimeOfDay? _time;
  String? _moveError;

  StudySession get _session => widget.session;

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

  void _startMoving(PlannerView view) {
    final start = view.localSlot(_session).start;
    final date = LocalDate.fromDateTime(start);
    setState(() {
      _isMoving = true;
      _moveError = null;
      _date = view.days.contains(date) ? date : view.today;
      _time = TimeOfDay(hour: start.hour, minute: start.minute);
    });
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(context: context, initialTime: _time!);
    if (time != null && mounted) setState(() => _time = time);
  }

  Future<void> _saveMove() async {
    final date = _date!;
    // Profile-local time in a UTC-shaped value, as the repository expects.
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
      sessionId: _session.id,
      newSlot: TimeSlot(
        start,
        start.add(Duration(minutes: _session.plannedMinutes)),
      ),
    );
    if (!mounted) return;
    setState(() => _isSavingMove = false);
    if (!moved) {
      final error = ref.read(plannerProposalProvider).error;
      controller.reject(); // Shown here; do not leave it for S17.
      setState(() => _moveError = plannerErrorMessage(error));
      return;
    }
    messenger.showSnackBar(const SnackBar(content: Text('Session moved.')));
    if (_session.isPinned) {
      // The rest of the plan is proposed again around the moved pin.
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
    final isSaving = ref.watch(plannerProposalProvider).isLoading;
    return PopScope(
      canPop: !_isSavingMove,
      child: Scaffold(
        appBar: AppBar(title: const Text('Study session')),
        body: ref
            .watch(plannerViewProvider)
            .when(
              loading: () => const LoadingView(label: 'Loading session…'),
              error: (_, _) => ErrorView(
                message: 'Could not load this session.',
                onRetry: () => retryPlannerView(ref),
              ),
              data: (view) => _body(view, isSaving),
            ),
      ),
    );
  }

  Widget _body(PlannerView view, bool isSaving) {
    final textTheme = Theme.of(context).textTheme;
    final task = view.tasks[_session.taskId];
    final course = view.courses[_session.courseId];
    final slot = view.localSlot(_session);
    final canLog =
        _session.status == SessionStatus.planned &&
        task != null &&
        task.status != AcademicTaskStatus.completed;
    // The timer is for studying now; a missed session can still be logged by
    // hand (time studied without the timer).
    final canStudy =
        _session.status == SessionStatus.planned &&
        !view.isMissed(_session) &&
        task != null &&
        task.status != AcademicTaskStatus.completed;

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
        Text(view.taskTitle(_session.taskId), style: textTheme.titleLarge),
        if (course != null) Text(course.name, style: textTheme.bodyMedium),
        const SizedBox(height: StudyFlowSpacing.md),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
            child: Column(
              children: [
                row('Status', sessionStatusLabel(view, _session)),
                row('Date', fullDateLabel(LocalDate.fromDateTime(slot.start))),
                row('Scheduled', slotTimeLabel(slot)),
                row(
                  'Planned duration',
                  formatStudyMinutes(_session.plannedMinutes),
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
        if (view.isMissed(_session))
          const PlannerBanner(
            'This session was missed. Generate a new plan from the Planner to '
            'reschedule the work.',
          ),
        if (_isMoving)
          _moveCard(view, isSaving)
        else ...[
          if (canStudy)
            FilledButton.icon(
              key: const Key('sessionStartTimer'),
              onPressed: () => _logWith(
                FocusTimerScreen(
                  taskId: task.id,
                  courseId: task.courseId,
                  taskTitle: task.title,
                  courseName: course?.name,
                  targetMinutes: _session.plannedMinutes,
                  remainingMinutes: task.remainingMinutes,
                  sessionId: _session.id,
                ),
              ),
              icon: const Icon(Icons.timer_outlined),
              label: const Text('Start focus timer'),
            ),
          const SizedBox(height: StudyFlowSpacing.sm),
          if (canLog) ...[
            OutlinedButton.icon(
              key: const Key('sessionLogManually'),
              onPressed: () => _logWith(
                ManualStudyLogScreen(
                  initialCourseId: task.courseId,
                  initialTaskId: task.id,
                  initialMinutes: _session.plannedMinutes,
                  sessionId: _session.id,
                ),
              ),
              icon: const Icon(Icons.edit_note_outlined),
              label: const Text('Log time manually'),
            ),
            const SizedBox(height: StudyFlowSpacing.sm),
          ],
          if (view.canMove(_session))
            OutlinedButton.icon(
              key: const Key('sessionMove'),
              onPressed: () => _startMoving(view),
              icon: const Icon(Icons.edit_calendar_outlined),
              label: const Text('Reschedule'),
            ),
        ],
      ],
    );
  }

  Widget _moveCard(PlannerView view, bool isSaving) {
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
                    onPressed: isSaving ? null : _saveMove,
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
