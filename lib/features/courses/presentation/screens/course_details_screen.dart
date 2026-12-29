import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/models.dart';
import '../../../calendar/domain/timetable.dart';
import '../../../calendar/presentation/screens/class_form_screen.dart';
import '../../../calendar/presentation/widgets/time_range_editor.dart'
    show formatStudyMinutes, isoWeekdayNames;
import '../../../statistics/domain/course_progress.dart';
import '../../../tasks/presentation/screens/add_edit_task_screen.dart';
import '../../../tasks/presentation/screens/task_details_screen.dart';
import '../../../tasks/presentation/widgets/task_card.dart';
import '../../../tasks/providers/task_providers.dart';
import '../../providers/course_details_provider.dart';
import '../widgets/course_card.dart';
import 'add_edit_course_screen.dart';

/// Course details: progress, classes and tasks.
class CourseDetailsScreen extends ConsumerWidget {
  const CourseDetailsScreen({super.key, required this.courseId});

  /// The course to show.
  final String courseId;

  /// Opens another screen.
  static Future<void> _open(BuildContext context, Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(courseDetailsProvider(courseId));
    final course = details.value?.course;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Course details'),
        actions: [
          // Archived courses cannot be edited.
          if (course != null && !course.isArchived)
            IconButton(
              tooltip: 'Edit course',
              onPressed: () =>
                  _open(context, AddEditCourseScreen(course: course)),
              icon: const Icon(Icons.edit_outlined),
            ),
          const SizedBox(width: StudyFlowSpacing.xs),
        ],
      ),
      body: details.when(
        loading: () => const LoadingView(label: 'Loading course…'),
        error: (_, _) => ErrorView(
          message: 'Could not load this course.',
          onRetry: () => retryCourseDetails(ref),
        ),
        data: (details) => details == null
            ? const EmptyStateView(
                icon: Icons.menu_book_outlined,
                title: 'Course not found',
              )
            : _body(context, ref, details),
      ),
    );
  }

  /// The page: info, progress, classes and tasks.
  Widget _body(BuildContext context, WidgetRef ref, CourseDetails details) {
    final textTheme = Theme.of(context).textTheme;
    final (:course, :tasks, :classes, :progress, :timeZoneId) = details;
    final isActive = !course.isArchived;
    return ListView(
      padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
      children: [
        // A note for archived courses.
        if (!isActive) ...[
          Text(
            'This course is archived. Its history is kept; restore it to edit '
            'it or add to it.',
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: StudyFlowSpacing.md),
        ],
        _InfoCard(course: course, studiedMinutes: progress.studiedMinutes),
        const SizedBox(height: StudyFlowSpacing.md),
        _ProgressCard(progress: progress),
        const SizedBox(height: StudyFlowSpacing.lg),
        _SectionHeader(
          title: 'Weekly classes',
          actionKey: const Key('courseAddClass'),
          actionLabel: 'Add class',
          onAction: isActive
              ? () => _open(context, ClassFormScreen(initialCourseId: courseId))
              : null,
        ),
        if (classes.isEmpty)
          Text('No weekly classes yet.', style: textTheme.bodySmall),
        // The weekly classes.
        for (final c in classes)
          Card(
            margin: const EdgeInsets.only(bottom: StudyFlowSpacing.listGap),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              title: Text(
                '${isoWeekdayNames[c.dayOfWeek]} · ${classTypeLabel(c.type)}',
              ),
              subtitle: Text(['${c.timeRange}', ?c.location].join(' · ')),
              trailing: isActive ? const Icon(Icons.chevron_right) : null,
              onTap: isActive
                  ? () => _open(context, ClassFormScreen(existing: c))
                  : null,
            ),
          ),
        const SizedBox(height: StudyFlowSpacing.lg),
        _SectionHeader(
          title: 'Tasks',
          actionKey: const Key('courseAddTask'),
          actionLabel: 'Add task',
          onAction: isActive
              ? () => _open(
                  context,
                  AddEditTaskScreen(
                    timeZoneId: timeZoneId,
                    initialCourseId: courseId,
                  ),
                )
              : null,
        ),
        if (tasks.isEmpty)
          Text('No tasks for this course yet.', style: textTheme.bodySmall),
        // The tasks of the course.
        for (final task in tasks)
          Padding(
            padding: const EdgeInsets.only(bottom: StudyFlowSpacing.listGap),
            child: TaskCard(
              task: task,
              courseName: course.code ?? course.name,
              timeZoneId: timeZoneId,
              now: ref.watch(taskClockProvider).now(),
              onTap: () => _open(
                context,
                TaskDetailsScreen(taskId: task.id, timeZoneId: timeZoneId),
              ),
            ),
          ),
      ],
    );
  }
}

/// Course colour, name and details.
class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.course, required this.studiedMinutes});

  final Course course;
  final int studiedMinutes;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hours = course.creditHours;
    // Course code and credit hours.
    final subtitle = [
      ?course.code,
      if (hours != null) '$hours credit ${hours == 1 ? 'hour' : 'hours'}',
    ].join(' · ');

    // One line: label and value.
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: StudyFlowSpacing.sm),
      child: Row(
        children: [
          Expanded(child: Text(label, style: textTheme.bodySmall)),
          const SizedBox(width: StudyFlowSpacing.md),
          Expanded(child: Text(value, textAlign: TextAlign.end)),
        ],
      ),
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
        child: Column(
          children: [
            Row(
              children: [
                CourseInitials(course: course),
                const SizedBox(width: StudyFlowSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(course.name, style: textTheme.titleMedium),
                      if (subtitle.isNotEmpty)
                        Text(subtitle, style: textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: StudyFlowSpacing.sm),
            row('Instructor', course.instructor ?? 'Not set'),
            row('Difficulty', courseDifficultyLabel(course.difficulty)),
            row('Logged study time', formatStudyMinutes(studiedMinutes)),
          ],
        ),
      ),
    );
  }
}

/// Completed tasks and study time.
class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.progress});

  final CourseProgress progress;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    // Null when there are no tasks.
    final completion = progress.completion;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Task progress', style: textTheme.titleMedium),
                ),
                if (completion != null)
                  Text(
                    '${(completion * 100).round()}%',
                    style: textTheme.titleMedium,
                  ),
              ],
            ),
            const SizedBox(height: StudyFlowSpacing.sm),
            if (completion != null) ...[
              LinearProgressIndicator(value: completion),
              const SizedBox(height: StudyFlowSpacing.sm),
            ],
            Text(
              completion == null
                  ? 'No tasks yet'
                  : '${progress.completedTasks} of ${progress.totalTasks} '
                        'tasks completed',
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// A section title with an optional button.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.actionKey,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final Key actionKey;
  final String actionLabel;

  /// Null hides the button.
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: StudyFlowSpacing.sm),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (onAction != null)
          TextButton.icon(
            key: actionKey,
            onPressed: onAction,
            icon: const Icon(Icons.add),
            label: Text(actionLabel),
          ),
      ],
    ),
  );
}
