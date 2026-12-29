import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/utils/time_zone_converter.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/academic_enums.dart';
import '../../../../models/academic_task.dart';
import '../../../../models/course.dart';
import '../../data/task_repository_failure.dart';
import '../../domain/task_form_input.dart';
import '../../../courses/providers/course_providers.dart';
import '../../providers/task_providers.dart';
import '../widgets/task_labels.dart';

class AddEditTaskScreen extends ConsumerStatefulWidget {
  const AddEditTaskScreen({
    super.key,
    required this.timeZoneId,
    this.task,
    this.initialCourseId,
  });

  final String timeZoneId;
  final AcademicTask? task;

  /// Course preselected for a new task (S07).
  final String? initialCourseId;

  @override
  ConsumerState<AddEditTaskScreen> createState() => _AddEditTaskScreenState();
}

class _AddEditTaskScreenState extends ConsumerState<AddEditTaskScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _estimateController;
  late final String _taskId;
  String? _courseId;
  late AcademicTaskType _type;
  late AcademicTaskPriority _priority;
  late AcademicTaskStatus _status;
  DateTime? _deadlineDate;
  int? _deadlineHour;
  int? _deadlineMinute;
  bool _deadlineChanged = false;
  Map<String, String> _errors = const {};

  bool get _isEditing => widget.task != null;

  // Fills the form with initial task values.
  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _taskId = task?.id ?? ref.read(taskIdGeneratorProvider)();
    _titleController = TextEditingController(text: task?.title);
    _descriptionController = TextEditingController(text: task?.description);
    _estimateController = TextEditingController(
      text: task?.estimatedMinutes.toString(),
    );
    _courseId = task?.courseId ?? widget.initialCourseId;
    _type = task?.type ?? AcademicTaskType.assignment;
    _priority = task?.priority ?? AcademicTaskPriority.medium;
    _status = task?.status ?? AcademicTaskStatus.pending;
    if (task != null) {
      try {
        final local = TimeZoneConverter.utcToLocal(
          task.deadline,
          widget.timeZoneId,
        );
        _deadlineDate = DateTime(local.year, local.month, local.day);
        _deadlineHour = local.hour;
        _deadlineMinute = local.minute;
      } on InvalidTimeZoneException {
        _errors = const {
          'deadline': 'Your profile time zone is invalid. Update it before editing deadlines.',
        };
      }
    }
  }

  // Releases the task form controllers.
  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _estimateController.dispose();
    super.dispose();
  }

  // Displays the add or edit task form.
  @override
  Widget build(BuildContext context) {
    final courses = ref.watch(taskCoursesProvider);
    final saving = ref.watch(taskControllerProvider).isLoading;
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit task' : 'Add task')),
      body: courses.when(
        loading: () => const LoadingView(label: 'Loading courses…'),
        error: (_, _) => ErrorView(
          message: 'Could not load courses. Please try again.',
          onRetry: () => ref.invalidate(allCoursesOf),
        ),
        data: (allCourses) => _form(
          context,
          allCourses.where((course) => !course.isArchived).toList(),
          saving,
        ),
      ),
    );
  }

  // Builds the task form and its controls.
  Widget _form(BuildContext context, List<Course> courses, bool saving) {
    final selectedIsActive = courses.any((course) => course.id == _courseId);
    final statusValues = _status == AcademicTaskStatus.completed
        ? const [AcademicTaskStatus.completed]
        : const [AcademicTaskStatus.pending, AcademicTaskStatus.inProgress];
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        StudyFlowSpacing.screenPadding,
        StudyFlowSpacing.sm,
        StudyFlowSpacing.screenPadding,
        StudyFlowSpacing.xxl,
      ),
      children: [
        DropdownButtonFormField<String>(
          key: const Key('taskCourseField'),
          isExpanded: true,
          initialValue: selectedIsActive ? _courseId : null,
          decoration: InputDecoration(
            labelText: 'Course',
            errorText: _errors['courseId'],
            helperText: !selectedIsActive && _isEditing
                ? 'The original course is archived. Choose an active course.'
                : null,
          ),
          items: courses
              .map(
                (course) => DropdownMenuItem(
                  value: course.id,
                  child: Text(course.name, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: saving
              ? null
              : (value) => setState(() => _courseId = value),
        ),
        if (courses.isEmpty) ...[
          const SizedBox(height: StudyFlowSpacing.xs),
          Text(
            'No active courses. Add or restore a course from the Courses tab first.',
            key: const Key('noActiveCoursesMessage'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: StudyFlowSpacing.md),
        TextField(
          key: const Key('taskTitleField'),
          controller: _titleController,
          enabled: !saving,
          decoration: InputDecoration(
            labelText: 'Task title',
            errorText: _errors['title'],
          ),
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        TextField(
          key: const Key('taskDescriptionField'),
          controller: _descriptionController,
          enabled: !saving,
          minLines: 3,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'Description (optional)',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        DropdownButtonFormField<AcademicTaskType>(
          key: const Key('taskTypeField'),
          isExpanded: true,
          initialValue: _type,
          decoration: const InputDecoration(labelText: 'Type'),
          items: AcademicTaskType.values
              .map(
                (type) => DropdownMenuItem(
                  value: type,
                  child: Text(taskTypeLabel(type)),
                ),
              )
              .toList(),
          onChanged: saving
              ? null
              : (value) => setState(() => _type = value ?? _type),
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        Text('Deadline', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: StudyFlowSpacing.xs),
        Text('Time zone: ${widget.timeZoneId}'),
        const SizedBox(height: StudyFlowSpacing.sm),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('taskDeadlineDateButton'),
                onPressed: saving ? null : _pickDate,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(_dateLabel(context)),
              ),
            ),
            const SizedBox(width: StudyFlowSpacing.sm),
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('taskDeadlineTimeButton'),
                onPressed: saving ? null : _pickTime,
                icon: const Icon(Icons.schedule),
                label: Text(_timeLabel(context)),
              ),
            ),
          ],
        ),
        if (_errors['deadline'] case final deadlineError?) ...[
          const SizedBox(height: StudyFlowSpacing.xs),
          Text(
            deadlineError,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: StudyFlowSpacing.md),
        DropdownButtonFormField<AcademicTaskPriority>(
          key: const Key('taskPriorityField'),
          isExpanded: true,
          initialValue: _priority,
          decoration: const InputDecoration(labelText: 'Priority'),
          items: AcademicTaskPriority.values
              .map(
                (priority) => DropdownMenuItem(
                  value: priority,
                  child: Text(taskPriorityLabel(priority)),
                ),
              )
              .toList(),
          onChanged: saving
              ? null
              : (value) => setState(() => _priority = value ?? _priority),
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        TextField(
          key: const Key('taskEstimateField'),
          controller: _estimateController,
          enabled: !saving,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Estimated duration (minutes)',
            errorText: _errors['estimatedMinutes'],
          ),
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        DropdownButtonFormField<AcademicTaskStatus>(
          key: const Key('taskStatusField'),
          isExpanded: true,
          initialValue: _status,
          decoration: InputDecoration(
            labelText: 'Status',
            errorText: _errors['status'],
            helperText: _status == AcademicTaskStatus.completed
                ? 'Completed tasks cannot be reopened in V1.'
                : 'Use the confirmation action to mark a task completed.',
          ),
          items: statusValues
              .map(
                (status) => DropdownMenuItem(
                  value: status,
                  child: Text(taskStatusLabel(status)),
                ),
              )
              .toList(),
          onChanged: saving || _status == AcademicTaskStatus.completed
              ? null
              : (value) => setState(() => _status = value ?? _status),
        ),
        const SizedBox(height: StudyFlowSpacing.xl),
        FilledButton(
          key: const Key('taskSaveButton'),
          onPressed: saving ? null : _save,
          child: Text(
            saving ? 'Saving…' : (_isEditing ? 'Save changes' : 'Add task'),
          ),
        ),
      ],
    );
  }

  // Formats the chosen deadline date.
  String _dateLabel(BuildContext context) {
    final date = _deadlineDate;
    return date == null
        ? 'Choose date'
        : MaterialLocalizations.of(context).formatMediumDate(date);
  }

  // Formats the chosen deadline time.
  String _timeLabel(BuildContext context) =>
      _deadlineHour == null || _deadlineMinute == null
      ? 'Choose time'
      : MaterialLocalizations.of(context).formatTimeOfDay(
          TimeOfDay(hour: _deadlineHour!, minute: _deadlineMinute!),
        );

  // Opens the deadline date picker.
  Future<void> _pickDate() async {
    final profileNow = TimeZoneConverter.utcToLocal(
      ref.read(taskClockProvider).now(),
      widget.timeZoneId,
    );
    final today = DateTime(profileNow.year, profileNow.month, profileNow.day);
    final value = await showDatePicker(
      context: context,
      initialDate: _deadlineDate ?? today,
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year + 20),
    );
    if (value != null && mounted) {
      setState(() {
        _deadlineDate = value;
        _deadlineChanged = true;
      });
    }
  }

  // Opens the deadline time picker.
  Future<void> _pickTime() async {
    final value = await showTimePicker(
      context: context,
      initialTime: _deadlineHour == null
          ? const TimeOfDay(hour: 17, minute: 0)
          : TimeOfDay(hour: _deadlineHour!, minute: _deadlineMinute!),
    );
    if (value != null && mounted) {
      setState(() {
        _deadlineHour = value.hour;
        _deadlineMinute = value.minute;
        _deadlineChanged = true;
      });
    }
  }

  TaskFormInput get _input => TaskFormInput(
    courseId: _courseId ?? '',
    title: _titleController.text,
    description: _descriptionController.text,
    type: _type,
    deadlineDate: _deadlineDate,
    deadlineHour: _deadlineHour,
    deadlineMinute: _deadlineMinute,
    timeZoneId: widget.timeZoneId,
    priority: _priority,
    estimatedMinutes: _estimateController.text,
    status: _status,
    isEditingCompleted: widget.task?.status == AcademicTaskStatus.completed,
    preservedDeadlineUtc: _isEditing && !_deadlineChanged
        ? widget.task!.deadline
        : null,
  );

  // Validates and saves the task.
  Future<void> _save() async {
    final input = _input;
    final errors = input.validate();
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      return;
    }
    final result = _isEditing
        ? await ref
              .read(taskControllerProvider.notifier)
              .update(widget.task!, input)
        : await ref
              .read(taskControllerProvider.notifier)
              .add(input, taskId: _taskId);
    if (!mounted) return;
    if (result.isSuccess) {
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(taskErrorMessage(result.failure!))),
      );
    }
  }
}
