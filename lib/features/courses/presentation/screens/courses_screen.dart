import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/course.dart';
import '../../data/course_repository_failure.dart';
import '../../providers/course_providers.dart';
import '../widgets/course_card.dart';
import 'add_edit_course_screen.dart';
import 'archived_courses_screen.dart';
import 'course_details_screen.dart';

class CoursesScreen extends ConsumerWidget {
  const CoursesScreen({super.key});

  // Displays the active courses and their actions.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(coursesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Courses'),
        actions: [
          IconButton.filledTonal(
            tooltip: 'Add course',
            onPressed: () => _openForm(context),
            icon: const Icon(Icons.add),
          ),
          const SizedBox(width: StudyFlowSpacing.sm),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: courses.when(
              loading: () => const LoadingView(label: 'Loading courses…'),
              error: (error, _) => ErrorView(
                message: _loadMessage(error),
                onRetry: () => ref.invalidate(coursesOf),
              ),
              data: (items) => items.isEmpty
                  ? EmptyStateView(
                      icon: Icons.menu_book_outlined,
                      title: 'No active courses',
                      message: 'Add your first course to start organizing your studies.',
                      actionLabel: 'Add course',
                      onAction: () => _openForm(context),
                    )
                  : _CourseList(courses: items),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                StudyFlowSpacing.screenPadding,
                StudyFlowSpacing.sm,
                StudyFlowSpacing.screenPadding,
                StudyFlowSpacing.md,
              ),
              child: Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ArchivedCoursesScreen(),
                    ),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(StudyFlowSpacing.md),
                    child: Row(
                      children: [
                        Icon(Icons.archive_outlined),
                        SizedBox(width: StudyFlowSpacing.md),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [Text('Archived courses')],
                          ),
                        ),
                        SizedBox(width: StudyFlowSpacing.sm),
                        Icon(Icons.chevron_right),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Opens the add course form.
  static Future<void> _openForm(BuildContext context) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const AddEditCourseScreen()),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Course added.')));
    }
  }
}

class _CourseList extends ConsumerWidget {
  const _CourseList({required this.courses});

  final List<Course> courses;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView.separated(
    padding: const EdgeInsets.fromLTRB(
      StudyFlowSpacing.screenPadding,
      StudyFlowSpacing.sm,
      StudyFlowSpacing.screenPadding,
      StudyFlowSpacing.lg,
    ),
    itemCount: courses.length + 1,
    separatorBuilder: (_, _) =>
        const SizedBox(height: StudyFlowSpacing.listGap),
    itemBuilder: (context, index) {
      if (index == 0) {
        return Padding(
          padding: const EdgeInsets.only(bottom: StudyFlowSpacing.xs),
          child: Text(
            '${courses.length} active ${courses.length == 1 ? 'course' : 'courses'}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        );
      }
      final course = courses[index - 1];
      return CourseCard(
        course: course,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CourseDetailsScreen(courseId: course.id),
          ),
        ),
        onEdit: () => _edit(context, course),
        onArchive: () => _archive(context, ref, course),
      );
    },
  );

  // Opens the form for an existing course.
  Future<void> _edit(BuildContext context, Course course) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddEditCourseScreen(course: course),
      ),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Course updated.')));
    }
  }

  // Confirms and archives the selected course.
  Future<void> _archive(
    BuildContext context,
    WidgetRef ref,
    Course course,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Archive ${course.name}?',
      message: 'The course will leave active lists and planning, but its history will be kept.',
      confirmLabel: 'Archive',
    );
    if (!confirmed || !context.mounted) return;

    final result = await ref
        .read(courseControllerProvider.notifier)
        .archive(course.id);
    if (!context.mounted) return;
    final message = result.isSuccess
        ? '${course.name} archived.'
        : courseErrorMessage(result.failure!);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

// Returns a friendly course loading error.
String _loadMessage(Object error) => error is CourseRepositoryFailure
    ? error.message
    : 'Could not load courses. Please try again.';
