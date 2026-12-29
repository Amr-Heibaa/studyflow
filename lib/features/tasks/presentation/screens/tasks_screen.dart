import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/academic_enums.dart';
import '../../../../models/academic_task.dart';
import '../../../../models/course.dart';
import '../../../profile/providers/profile_providers.dart';
import '../../../profile/presentation/widgets/profile_button.dart';
import '../../data/task_repository_failure.dart';
import '../../../courses/providers/course_providers.dart';
import '../../providers/task_providers.dart';
import '../widgets/task_card.dart';
import '../widgets/task_labels.dart';
import 'add_edit_task_screen.dart';
import 'task_details_screen.dart';
import 'task_drafts_screen.dart';

class TasksScreen extends ConsumerWidget {
  const TasksScreen({super.key, this.onScanTask});

  /// Opens the scanner (S19). The app shell supplies it (D-038).
  final VoidCallback? onScanTask;

  // Displays the task list and search or filter controls.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(studentProfileProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tasks'),
        actions: [
          const ProfileButton(),
          IconButton(
            tooltip: 'Drafts',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const TaskDraftsScreen()),
            ),
            icon: const Icon(Icons.edit_note),
          ),
          IconButton.filledTonal(
            tooltip: 'Add task',
            onPressed: profile.value == null
                ? null
                : () => _openAdd(context, profile.value!.timeZone),
            icon: const Icon(Icons.add),
          ),
          const SizedBox(width: StudyFlowSpacing.sm),
        ],
      ),
      body: profile.when(
        loading: () => const LoadingView(label: 'Loading tasks…'),
        error: (_, _) => ErrorView(
          message: 'Could not load your profile time zone.',
          onRetry: () => ref.invalidate(studentProfileOf),
        ),
        data: (value) {
          if (value == null) {
            return const ErrorView(
              message: 'Your profile is missing. Sign in again to continue.',
            );
          }
          return _TaskBody(timeZoneId: value.timeZone, onScanTask: onScanTask);
        },
      ),
    );
  }

  // Opens the add task form.
  static Future<void> _openAdd(BuildContext context, String timeZoneId) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddEditTaskScreen(timeZoneId: timeZoneId),
      ),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Task added.')));
    }
  }
}

class _TaskBody extends ConsumerStatefulWidget {
  const _TaskBody({required this.timeZoneId, required this.onScanTask});

  final String timeZoneId;
  final VoidCallback? onScanTask;

  @override
  ConsumerState<_TaskBody> createState() => _TaskBodyState();
}

class _TaskBodyState extends ConsumerState<_TaskBody> {
  Timer? _deadlineRefresh;

  // Initializes the search or filter controls.
  @override
  void initState() {
    super.initState();
    _deadlineRefresh = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  // Releases the screen controllers.
  @override
  void dispose() {
    _deadlineRefresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(filteredTasksProvider);
    final courses = ref.watch(taskCoursesProvider);
    final filter = ref.watch(taskFilterProvider);
    if (courses.hasError) {
      return ErrorView(
        message: 'Could not load task courses. Please try again.',
        onRetry: () => ref.invalidate(allCoursesOf),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            StudyFlowSpacing.screenPadding,
            StudyFlowSpacing.sm,
            StudyFlowSpacing.screenPadding,
            0,
          ),
          child: Column(
            children: [
              const _TaskSearchField(),
              const SizedBox(height: StudyFlowSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      key: const Key('taskFilterButton'),
                      onPressed: courses.value == null
                          ? null
                          : () => _showFilters(context, ref, courses.value!),
                      icon: const Icon(Icons.filter_list),
                      label: Text(
                        filter.activeFilterCount == 0
                            ? 'Filters'
                            : 'Filters (${filter.activeFilterCount})',
                      ),
                    ),
                  ),
                  const SizedBox(width: StudyFlowSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('scanTaskButton'),
                      onPressed: widget.onScanTask,
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('Scan task'),
                    ),
                  ),
                ],
              ),
              if (widget.onScanTask == null) ...[
                const SizedBox(height: StudyFlowSpacing.xs),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    'Scanner unavailable until its integration task is merged.',
                    key: const Key('scannerUnavailableMessage'),
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: StudyFlowSpacing.sm),
        Expanded(
          child: tasks.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => ErrorView(
              message: error is TaskRepositoryFailure
                  ? error.message
                  : 'Could not load tasks. Please try again.',
              onRetry: () => ref.invalidate(tasksOf),
            ),
            data: (items) => items.isEmpty
                ? EmptyStateView(
                    icon: Icons.checklist_outlined,
                    title:
                        filter.search.trim().isEmpty &&
                            filter.activeFilterCount == 0
                        ? 'No tasks yet'
                        : 'No matching tasks',
                    message:
                        filter.search.trim().isEmpty &&
                            filter.activeFilterCount == 0
                        ? 'Add your first academic task to start planning.'
                        : 'Change your search or clear some filters.',
                    actionLabel:
                        filter.search.trim().isEmpty &&
                            filter.activeFilterCount == 0
                        ? 'Add task'
                        : 'Clear filters',
                    onAction:
                        filter.search.trim().isEmpty &&
                            filter.activeFilterCount == 0
                        ? () => TasksScreen._openAdd(context, widget.timeZoneId)
                        : ref.read(taskFilterProvider.notifier).clear,
                  )
                : _TaskList(
                    items: items,
                    courses: courses.value ?? const [],
                    timeZoneId: widget.timeZoneId,
                  ),
          ),
        ),
      ],
    );
  }

  // Opens the task filter sheet.
  Future<void> _showFilters(
    BuildContext context,
    WidgetRef ref,
    List<Course> courses,
  ) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _TaskFilterSheet(courses: courses),
  );
}

class _TaskSearchField extends ConsumerStatefulWidget {
  const _TaskSearchField();

  @override
  ConsumerState<_TaskSearchField> createState() => _TaskSearchFieldState();
}

class _TaskSearchFieldState extends ConsumerState<_TaskSearchField> {
  late final TextEditingController _controller;

  // Initializes the search or filter controls.
  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ref.read(taskFilterProvider).search,
    );
  }

  // Releases the screen controllers.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(taskFilterProvider.select((value) => value.search), (_, next) {
      if (_controller.text == next) return;
      _controller.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    });
    return TextField(
      key: const Key('taskSearchField'),
      controller: _controller,
      onChanged: ref.read(taskFilterProvider.notifier).setSearch,
      decoration: const InputDecoration(
        hintText: 'Search tasks by title',
        prefixIcon: Icon(Icons.search),
      ),
    );
  }
}

class _TaskList extends ConsumerWidget {
  const _TaskList({
    required this.items,
    required this.courses,
    required this.timeZoneId,
  });

  final List<AcademicTask> items;
  final List<Course> courses;
  final String timeZoneId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView.separated(
    padding: const EdgeInsets.fromLTRB(
      StudyFlowSpacing.screenPadding,
      0,
      StudyFlowSpacing.screenPadding,
      StudyFlowSpacing.xl,
    ),
    itemCount: items.length,
    separatorBuilder: (_, _) =>
        const SizedBox(height: StudyFlowSpacing.listGap),
    itemBuilder: (context, index) {
      final task = items[index];
      return TaskCard(
        task: task,
        courseName: _courseName(task.courseId),
        timeZoneId: timeZoneId,
        now: ref.watch(taskClockProvider).now(),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                TaskDetailsScreen(taskId: task.id, timeZoneId: timeZoneId),
          ),
        ),
      );
    },
  );

  // Finds the course name for a task.
  String _courseName(String id) {
    for (final course in courses) {
      if (course.id == id) {
        return course.isArchived ? '${course.name} (archived)' : course.name;
      }
    }
    return 'Unknown course';
  }
}

class _TaskFilterSheet extends ConsumerWidget {
  const _TaskFilterSheet({required this.courses});

  final List<Course> courses;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(taskFilterProvider);
    final controller = ref.read(taskFilterProvider.notifier);
    return SafeArea(
      child: KeyedSubtree(
        key: ValueKey(
          '${value.courseId}-${value.type}-${value.status}-${value.priority}',
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Filter tasks',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: controller.clear,
                  child: const Text('Clear'),
                ),
              ],
            ),
            const SizedBox(height: StudyFlowSpacing.md),
            DropdownButtonFormField<String?>(
              key: const Key('taskCourseFilter'),
              isExpanded: true,
              initialValue: value.courseId,
              decoration: const InputDecoration(labelText: 'Course'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All courses'),
                ),
                ...courses.map(
                  (course) => DropdownMenuItem<String?>(
                    value: course.id,
                    child: Text(
                      course.isArchived
                          ? '${course.name} (archived)'
                          : course.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: controller.setCourse,
            ),
            const SizedBox(height: StudyFlowSpacing.md),
            DropdownButtonFormField<AcademicTaskType?>(
              key: const Key('taskTypeFilter'),
              isExpanded: true,
              initialValue: value.type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                const DropdownMenuItem<AcademicTaskType?>(
                  value: null,
                  child: Text('All types'),
                ),
                ...AcademicTaskType.values.map(
                  (type) => DropdownMenuItem<AcademicTaskType?>(
                    value: type,
                    child: Text(taskTypeLabel(type)),
                  ),
                ),
              ],
              onChanged: controller.setType,
            ),
            const SizedBox(height: StudyFlowSpacing.md),
            DropdownButtonFormField<AcademicTaskStatus?>(
              key: const Key('taskStatusFilter'),
              isExpanded: true,
              initialValue: value.status,
              decoration: const InputDecoration(labelText: 'Status'),
              items: [
                const DropdownMenuItem<AcademicTaskStatus?>(
                  value: null,
                  child: Text('All statuses'),
                ),
                ...AcademicTaskStatus.values.map(
                  (status) => DropdownMenuItem<AcademicTaskStatus?>(
                    value: status,
                    child: Text(taskStatusLabel(status)),
                  ),
                ),
              ],
              onChanged: controller.setStatus,
            ),
            const SizedBox(height: StudyFlowSpacing.md),
            DropdownButtonFormField<AcademicTaskPriority?>(
              key: const Key('taskPriorityFilter'),
              isExpanded: true,
              initialValue: value.priority,
              decoration: const InputDecoration(labelText: 'Priority'),
              items: [
                const DropdownMenuItem<AcademicTaskPriority?>(
                  value: null,
                  child: Text('All priorities'),
                ),
                ...AcademicTaskPriority.values.map(
                  (priority) => DropdownMenuItem<AcademicTaskPriority?>(
                    value: priority,
                    child: Text(taskPriorityLabel(priority)),
                  ),
                ),
              ],
              onChanged: controller.setPriority,
            ),
            const SizedBox(height: StudyFlowSpacing.lg),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Show results'),
            ),
          ],
        ),
      ),
    );
  }
}
