import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/utils/time_zone_converter.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/academic_enums.dart';
import '../../../../models/academic_task.dart';
import '../../../../models/course.dart';
import '../../../study_tracking/presentation/screens/manual_study_log_screen.dart';
import '../../data/task_repository_failure.dart';
import '../../providers/task_providers.dart';
import '../widgets/task_labels.dart';
import 'add_edit_task_screen.dart';

class TaskDetailsScreen extends ConsumerWidget {
  const TaskDetailsScreen({
    super.key,
    required this.taskId,
    required this.timeZoneId,
  });

  final String taskId;
  final String timeZoneId;

  // Displays the selected task and its actions.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider);
    final courses = ref.watch(taskCoursesProvider);
    final saving = ref.watch(taskControllerProvider).isLoading;
    return tasks.when(
      loading: () => const Scaffold(body: LoadingView(label: 'Loading task…')),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Task details')),
        body: ErrorView(
          message: taskErrorMessage(error),
          onRetry: () => ref.invalidate(tasksOf),
        ),
      ),
      data: (items) {
        AcademicTask? task;
        for (final item in items) {
          if (item.id == taskId) task = item;
        }
        if (task == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Task details')),
            body: const EmptyStateView(
              icon: Icons.task_alt,
              title: 'Task no longer available',
              message: 'It may have been deleted on another device.',
            ),
          );
        }
        final currentTask = task;
        return courses.when(
          loading: () =>
              const Scaffold(body: LoadingView(label: 'Loading task…')),
          error: (_, _) =>
              _content(context, ref, currentTask, 'Unknown course', saving),
          data: (values) => _content(
            context,
            ref,
            currentTask,
            _courseName(values, currentTask.courseId),
            saving,
            // S22 lists only open tasks of active courses.
            canLogTime:
                currentTask.status != AcademicTaskStatus.completed &&
                values.any(
                  (c) => c.id == currentTask.courseId && !c.isArchived,
                ),
          ),
        );
      },
    );
  }

  // Displays task details and available actions.
  Widget _content(
    BuildContext context,
    WidgetRef ref,
    AcademicTask task,
    String courseName,
    bool saving, {
    bool canLogTime = false,
  }) {
    String deadlineValue;
    try {
      final localDeadline = TimeZoneConverter.utcToLocal(
        task.deadline,
        timeZoneId,
      );
      final date = MaterialLocalizations.of(context).formatMediumDate(
        DateTime(localDeadline.year, localDeadline.month, localDeadline.day),
      );
      final time = MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay(hour: localDeadline.hour, minute: localDeadline.minute),
      );
      deadlineValue = '$date · $time ($timeZoneId)';
    } on TimeZoneConversionException {
      deadlineValue =
          'Unavailable — update the invalid profile time zone ($timeZoneId)';
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Task details'),
        actions: [
          IconButton(
            tooltip: 'Edit task',
            onPressed: saving ? null : () => _edit(context, task),
            icon: const Icon(Icons.edit_outlined),
          ),
          const SizedBox(width: StudyFlowSpacing.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          StudyFlowSpacing.screenPadding,
          StudyFlowSpacing.sm,
          StudyFlowSpacing.screenPadding,
          StudyFlowSpacing.xxl,
        ),
        children: [
          Text(task.title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: StudyFlowSpacing.xs),
          Text(courseName, style: Theme.of(context).textTheme.bodyMedium),
          if (task.description case final description?) ...[
            const SizedBox(height: StudyFlowSpacing.lg),
            Text(description),
          ],
          const SizedBox(height: StudyFlowSpacing.lg),
          _Detail(label: 'Type', value: taskTypeLabel(task.type)),
          _Detail(label: 'Priority', value: taskPriorityLabel(task.priority)),
          _Detail(label: 'Status', value: taskStatusLabel(task.status)),
          _Detail(label: 'Deadline', value: deadlineValue),
          _Detail(
            label: 'Workload',
            value:
                '${task.remainingMinutes} of ${task.estimatedMinutes} minutes remaining',
          ),
          _Detail(
            label: 'Source',
            value: task.source == AcademicTaskSource.ocr ? 'Scanner' : 'Manual',
          ),
          const SizedBox(height: StudyFlowSpacing.lg),
          if (task.status != AcademicTaskStatus.completed)
            FilledButton.icon(
              key: const Key('completeTaskButton'),
              onPressed: saving ? null : () => _complete(context, ref, task),
              icon: const Icon(Icons.task_alt),
              label: const Text('Mark completed'),
            ),
          const SizedBox(height: StudyFlowSpacing.sm),
          if (canLogTime) ...[
            OutlinedButton.icon(
              key: const Key('logTimeButton'),
              onPressed: saving
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<bool>(
                        builder: (_) => ManualStudyLogScreen(
                          initialCourseId: task.courseId,
                          initialTaskId: task.id,
                        ),
                      ),
                    ),
              icon: const Icon(Icons.edit_note_outlined),
              label: const Text('Log study time'),
            ),
            const SizedBox(height: StudyFlowSpacing.sm),
          ],
          OutlinedButton.icon(
            key: const Key('deleteTaskButton'),
            onPressed: saving ? null : () => _delete(context, ref, task),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete task'),
          ),
        ],
      ),
    );
  }

  // Opens the edit task form.
  Future<void> _edit(BuildContext context, AcademicTask task) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddEditTaskScreen(task: task, timeZoneId: timeZoneId),
      ),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Task updated.')));
    }
  }

  // Confirms and completes the task.
  Future<void> _complete(
    BuildContext context,
    WidgetRef ref,
    AcademicTask task,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Complete ${task.title}?',
      message: 'This marks the academic task completed. Study-session progress stays separate.',
      confirmLabel: 'Complete',
    );
    if (!confirmed || !context.mounted) return;
    final result = await ref
        .read(taskControllerProvider.notifier)
        .complete(task.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.isSuccess
              ? 'Task completed.'
              : taskErrorMessage(result.failure!),
        ),
      ),
    );
  }

  // Confirms and soft-deletes the task.
  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    AcademicTask task,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete ${task.title}?',
      message:
          'The task leaves active lists, but its study history is preserved.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    final result = await ref
        .read(taskControllerProvider.notifier)
        .delete(task.id);
    if (!context.mounted) return;
    if (result.isSuccess) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Task deleted.')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(taskErrorMessage(result.failure!))),
      );
    }
  }

  // Finds the name of the task's course.
  static String _courseName(List<Course> courses, String courseId) {
    for (final course in courses) {
      if (course.id == courseId) {
        return course.isArchived ? '${course.name} (archived)' : course.name;
      }
    }
    return 'Unknown course';
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: StudyFlowSpacing.md),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(child: Text(value)),
      ],
    ),
  );
}
