import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/academic_enums.dart';
import '../../../../models/academic_task.dart';
import '../../../../models/course.dart';
import '../../../courses/providers/course_providers.dart';
import '../../../../models/study_log.dart';
import '../../../tasks/providers/task_providers.dart';
import '../../data/study_log_repository_failure.dart';
import '../../domain/manual_log_input.dart';
import '../../providers/study_tracking_providers.dart';
import '../widgets/exhausted_estimate.dart';

/// S22 Manual Study Log (SF-022): record time studied without the timer.
///
/// Reached from S18 (SF-028) and S11 (SF-034). Callers may prefill the course,
/// task and minutes. Pops with `true` after a log was stored, `false` or `null`
/// when cancelled. Cancelling never records.
class ManualStudyLogScreen extends ConsumerStatefulWidget {
  const ManualStudyLogScreen({
    super.key,
    this.initialCourseId,
    this.initialTaskId,
    this.initialMinutes,
    this.sessionId,
  }) : assert(
         sessionId == null ||
             (initialCourseId != null && initialTaskId != null),
         'a session log needs its course and task',
       );

  final String? initialCourseId;
  final String? initialTaskId;
  final int? initialMinutes;

  /// The planned session being logged (SF-028), from S18. The course and task
  /// are then fixed to the session's, and the log uses
  /// `StudyLog.idForSession`, so the session is logged at most once whether
  /// by this form or by the focus timer.
  final String? sessionId;

  @override
  ConsumerState<ManualStudyLogScreen> createState() =>
      _ManualStudyLogScreenState();
}

class _ManualStudyLogScreenState extends ConsumerState<ManualStudyLogScreen> {
  static const _quickMinutes = [25, 50, 90, 120];

  late final TextEditingController _minutesController;
  late final TextEditingController _notesController;

  /// One ID per opened form, reused by every save attempt, so a double tap
  /// or a retry after a failure can never store two logs.
  late final String _logId;
  String? _courseId;
  String? _taskId;
  int _daysAgo = 0;
  Map<String, String> _errors = const {};

  @override
  void initState() {
    super.initState();
    final sessionId = widget.sessionId;
    _logId = sessionId == null
        ? ref.read(studyLogIdGeneratorProvider)()
        : StudyLog.idForSession(sessionId);
    _courseId = widget.initialCourseId;
    _taskId = widget.initialTaskId;
    _minutesController = TextEditingController(
      text: widget.initialMinutes?.toString(),
    );
    _notesController = TextEditingController();
  }

  @override
  void dispose() {
    _minutesController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A session's course is fixed, and may have been archived since (SFP-38).
    final fixedCourse = widget.sessionId != null;
    final courses = ref.watch(
      fixedCourse ? taskCoursesProvider : coursesProvider,
    );
    final tasks = ref.watch(tasksProvider);
    final saving = ref.watch(studyLogControllerProvider).isLoading;
    // Keeps the exhausted-estimate "Mark complete" save alive.
    ref.watch(taskControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Log study time')),
      body: switch ((courses, tasks)) {
        (AsyncError(), _) => ErrorView(
          message: 'Could not load your courses. Please try again.',
          onRetry: () => ref.invalidate(fixedCourse ? allCoursesOf : coursesOf),
        ),
        (_, AsyncError()) => ErrorView(
          message: 'Could not load your tasks. Please try again.',
          onRetry: () => ref.invalidate(tasksOf),
        ),
        (
          AsyncData(value: final courseList),
          AsyncData(value: final taskList),
        ) =>
          _form(context, courseList, taskList, saving),
        _ => const LoadingView(label: 'Loading courses and tasks…'),
      },
    );
  }

  Widget _form(
    BuildContext context,
    List<Course> courses,
    List<AcademicTask> allTasks,
    bool saving,
  ) {
    final theme = Theme.of(context);
    final courseIsActive = courses.any((course) => course.id == _courseId);
    final courseTasks = allTasks
        .where(
          (task) =>
              task.courseId == _courseId &&
              task.status != AcademicTaskStatus.completed,
        )
        .toList();
    final taskIsListed = courseTasks.any((task) => task.id == _taskId);
    final selectedTask = taskIsListed
        ? courseTasks.firstWhere((task) => task.id == _taskId)
        : null;
    final usesUpEstimate =
        selectedTask != null &&
        _usesUpEstimate(selectedTask, _minutesController.text);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        StudyFlowSpacing.screenPadding,
        StudyFlowSpacing.sm,
        StudyFlowSpacing.screenPadding,
        StudyFlowSpacing.xxl,
      ),
      children: [
        DropdownButtonFormField<String>(
          key: const Key('manualLogCourseField'),
          isExpanded: true,
          initialValue: courseIsActive ? _courseId : null,
          decoration: InputDecoration(
            labelText: 'Course',
            errorText: _errors['courseId'],
          ),
          items: courses
              .map(
                (course) => DropdownMenuItem(
                  value: course.id,
                  child: Text(course.name, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: saving || widget.sessionId != null
              ? null
              : (value) => setState(() {
                  if (value != _courseId) _taskId = null;
                  _courseId = value;
                }),
        ),
        if (courses.isEmpty) ...[
          const SizedBox(height: StudyFlowSpacing.xs),
          Text(
            'No active courses. Add a course from the Courses tab first.',
            key: const Key('manualLogNoCoursesMessage'),
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: StudyFlowSpacing.md),
        // A new course rebuilds the task field so it forgets the old choice.
        KeyedSubtree(
          key: ValueKey('manualLogTasksFor-$_courseId'),
          child: DropdownButtonFormField<String>(
            key: const Key('manualLogTaskField'),
            isExpanded: true,
            initialValue: taskIsListed ? _taskId : null,
            decoration: InputDecoration(
              labelText: 'Task',
              errorText: _errors['taskId'],
            ),
            items: courseTasks
                .map(
                  (task) => DropdownMenuItem(
                    value: task.id,
                    child: Text(task.title, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: saving || _courseId == null || widget.sessionId != null
                ? null
                : (value) => setState(() => _taskId = value),
          ),
        ),
        if (courseIsActive && courseTasks.isEmpty) ...[
          const SizedBox(height: StudyFlowSpacing.xs),
          Text(
            'This course has no open tasks. Add a task first.',
            key: const Key('manualLogNoTasksMessage'),
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: StudyFlowSpacing.md),
        TextField(
          key: const Key('manualLogMinutesField'),
          controller: _minutesController,
          enabled: !saving,
          keyboardType: TextInputType.number,
          // Rebuild so the remaining-estimate warning follows the input.
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Actual study duration (minutes)',
            errorText: _errors['minutes'],
          ),
        ),
        const SizedBox(height: StudyFlowSpacing.sm),
        Wrap(
          spacing: StudyFlowSpacing.sm,
          runSpacing: StudyFlowSpacing.xs,
          children: [
            for (final minutes in _quickMinutes)
              ActionChip(
                key: Key('manualLogQuick$minutes'),
                label: Text(_minutesLabel(minutes)),
                onPressed: saving
                    ? null
                    : () =>
                          setState(() => _minutesController.text = '$minutes'),
              ),
          ],
        ),
        const SizedBox(height: StudyFlowSpacing.lg),
        Text('When did you study?', style: theme.textTheme.titleMedium),
        const SizedBox(height: StudyFlowSpacing.sm),
        Wrap(
          spacing: StudyFlowSpacing.sm,
          runSpacing: StudyFlowSpacing.xs,
          children: [
            for (var day = 0; day <= ManualLogInput.maxDaysAgo; day++)
              ChoiceChip(
                key: Key('manualLogDay$day'),
                label: Text(_dayLabel(day)),
                selected: _daysAgo == day,
                onSelected: saving
                    ? null
                    : (_) => setState(() => _daysAgo = day),
              ),
          ],
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        TextField(
          key: const Key('manualLogNotesField'),
          controller: _notesController,
          enabled: !saving,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Notes (optional)',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        if (usesUpEstimate) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline,
                size: 18,
                color: theme.colorScheme.tertiary,
              ),
              const SizedBox(width: StudyFlowSpacing.xs),
              Expanded(
                child: Text(
                  'This uses up the remaining estimate '
                  '(${selectedTask.remainingMinutes} min left). The task '
                  'stays open: mark it complete, or raise its estimate if '
                  'work is left.',
                  key: const Key('manualLogZeroRemainingWarning'),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: StudyFlowSpacing.sm),
        ],
        Text(
          "Logging time reduces the task's remaining estimate. "
          'It does not mark the task completed.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: StudyFlowSpacing.xl),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const Key('manualLogCancelButton'),
                onPressed: saving
                    ? null
                    : () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: StudyFlowSpacing.sm),
            Expanded(
              child: FilledButton(
                key: const Key('manualLogSaveButton'),
                onPressed: saving ? null : _save,
                child: Text(saving ? 'Saving…' : 'Save study log'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _save() async {
    final input = ManualLogInput(
      courseId: _courseId,
      taskId: _taskId,
      minutesText: _minutesController.text,
      daysAgo: _daysAgo,
      notes: _notesController.text,
      sessionId: widget.sessionId,
    );
    final errors = input.validate();
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;

    final log = input.toStudyLog(
      id: _logId,
      now: ref.read(studyTrackingClockProvider).now(),
    );
    final task = _taskById(ref.read(tasksProvider).value, log.taskId);
    final exhausts =
        task != null && _usesUpEstimate(task, _minutesController.text);
    final controller = ref.read(studyLogControllerProvider.notifier);
    final outcome = await controller.record(log);
    if (!mounted) return;
    switch (outcome) {
      case StudyLogSaveOutcome.recorded:
        final navigator = Navigator.of(context);
        if (exhausts) {
          await offerToCompleteTask(context, ref, taskId: log.taskId);
          if (!mounted) return;
        } else {
          _showSaved('Study log saved. Task status unchanged.');
        }
        navigator.pop(true);
      case StudyLogSaveOutcome.alreadyRecorded:
        _showSaved(
          widget.sessionId == null
              ? 'Your study time was already saved. Nothing was added twice.'
              : 'This session was already logged. Nothing was added twice.',
        );
        Navigator.of(context).pop(true);
      case StudyLogSaveOutcome.busy:
        break;
      case StudyLogSaveOutcome.failed:
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                studyLogErrorMessage(
                  ref.read(studyLogControllerProvider).error,
                ),
              ),
            ),
          );
    }
  }

  void _showSaved(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

AcademicTask? _taskById(List<AcademicTask>? tasks, String id) {
  for (final task in tasks ?? const <AcademicTask>[]) {
    if (task.id == id) return task;
  }
  return null;
}

/// Whether logging [minutesText] brings [task]'s remaining estimate to 0.
bool _usesUpEstimate(AcademicTask task, String minutesText) {
  final minutes = int.tryParse(minutesText.trim());
  return minutes != null &&
      minutes >= ManualLogInput.minMinutes &&
      minutes >= task.remainingMinutes;
}

String _minutesLabel(int minutes) {
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours == 0) return '$minutes min';
  return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
}

String _dayLabel(int daysAgo) => switch (daysAgo) {
  0 => 'Today',
  1 => 'Yesterday',
  _ => '$daysAgo days ago',
};
