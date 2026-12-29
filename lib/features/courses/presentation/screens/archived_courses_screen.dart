import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/course.dart';
import '../../data/course_repository_failure.dart';
import '../../providers/course_providers.dart';
import '../widgets/course_card.dart';
import 'course_details_screen.dart';

class ArchivedCoursesScreen extends ConsumerWidget {
  const ArchivedCoursesScreen({super.key});

  // Displays the archived courses list.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final archived = ref.watch(archivedCoursesProvider);
    final restoring = ref.watch(courseControllerProvider).isLoading;
    return Scaffold(
      appBar: AppBar(title: const Text('Archived courses')),
      body: archived.when(
        loading: () => const LoadingView(label: 'Loading archived courses…'),
        error: (error, _) => ErrorView(
          message: error is CourseRepositoryFailure
              ? error.message
              : 'Could not load archived courses. Please try again.',
          onRetry: () => ref.invalidate(allCoursesOf),
        ),
        data: (courses) => courses.isEmpty
            ? const EmptyStateView(
                icon: Icons.archive_outlined,
                title: 'No archived courses',
                message: 'Courses you archive will appear here.',
              )
            : _ArchivedList(courses: courses, restoring: restoring),
      ),
    );
  }
}

class _ArchivedList extends ConsumerWidget {
  const _ArchivedList({required this.courses, required this.restoring});

  final List<Course> courses;
  final bool restoring;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView.separated(
    padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
    itemCount: courses.length + 1,
    separatorBuilder: (_, _) =>
        const SizedBox(height: StudyFlowSpacing.listGap),
    itemBuilder: (context, index) {
      if (index == 0) {
        return Padding(
          padding: const EdgeInsets.only(bottom: StudyFlowSpacing.sm),
          child: Text(
            'Archived courses stay out of active lists and planning. Their history is kept.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        );
      }
      final course = courses[index - 1];
      return ArchivedCourseCard(
        course: course,
        isRestoring: restoring,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CourseDetailsScreen(courseId: course.id),
          ),
        ),
        onRestore: () => _restore(context, ref, course),
      );
    },
  );

  // Asks the controller to restore a course.
  Future<void> _restore(
    BuildContext context,
    WidgetRef ref,
    Course course,
  ) async {
    final result = await ref
        .read(courseControllerProvider.notifier)
        .restore(course.id);
    if (!context.mounted) return;
    final message = result.isSuccess
        ? '${course.name} restored.'
        : courseErrorMessage(result.failure!);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
