import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/course.dart';
import '../../../../models/timetable_class.dart';
import '../../../courses/providers/course_providers.dart';
import '../../domain/timetable.dart';
import '../../providers/timetable_providers.dart';
import '../widgets/time_range_editor.dart';
import 'class_form_screen.dart';

/// Weekly timetable list (SF-014). A simple stand-in until the calendar
/// (S13, SF-016) shows classes in its daily and weekly views; it opens S14
/// to add, edit or delete a class.
class TimetableScreen extends ConsumerWidget {
  const TimetableScreen({super.key});

  static Future<void> _open(BuildContext context, {TimetableClass? existing}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ClassFormScreen(existing: existing),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final classes = ref.watch(visibleClassesProvider);
    final courses = {
      for (final c in ref.watch(activeCoursesProvider).value ?? <Course>[])
        c.id: c,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Timetable')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('addClass'),
        onPressed: () => _open(context),
        icon: const Icon(Icons.add),
        label: const Text('Add class'),
      ),
      body: switch (classes) {
        AsyncValue(value: final List<TimetableClass> list) when list.isEmpty =>
          EmptyStateView(
            icon: Icons.event_note_outlined,
            title: 'No classes yet',
            message:
                'Add your lectures, tutorials and labs so the planner keeps '
                'study time free around them.',
            actionLabel: 'Add class',
            onAction: () => _open(context),
          ),
        AsyncValue(value: final List<TimetableClass> list) => ListView(
          padding: const EdgeInsets.fromLTRB(
            StudyFlowSpacing.screenPadding,
            StudyFlowSpacing.sm,
            StudyFlowSpacing.screenPadding,
            96,
          ),
          children: [
            for (var day = 1; day <= 7; day++)
              if (list.any((c) => c.dayOfWeek == day)) ...[
                Padding(
                  padding: const EdgeInsets.only(
                    top: StudyFlowSpacing.md,
                    bottom: StudyFlowSpacing.sm,
                  ),
                  child: Text(
                    isoWeekdayNames[day]!,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                for (final c in list.where((c) => c.dayOfWeek == day))
                  _ClassCard(
                    timetableClass: c,
                    course: courses[c.courseId],
                    onTap: () => _open(context, existing: c),
                  ),
              ],
          ],
        ),
        AsyncValue(hasError: true) => ErrorView(
          title: 'Could not load your timetable',
          message: timetableErrorMessage,
          onRetry: () => ref.invalidate(timetableClassesProvider),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

class _ClassCard extends StatelessWidget {
  const _ClassCard({
    required this.timetableClass,
    required this.course,
    required this.onTap,
  });

  final TimetableClass timetableClass;
  final Course? course;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = timetableClass;
    final swatch = course == null
        ? theme.colorScheme.outline
        : Color(int.parse(course!.color.substring(1), radix: 16) | 0xFF000000);
    return Card(
      margin: const EdgeInsets.only(bottom: StudyFlowSpacing.listGap),
      child: ListTile(
        key: Key('class-${c.id}'),
        onTap: onTap,
        leading: Container(
          width: 6,
          height: 40,
          decoration: BoxDecoration(
            color: swatch,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        title: Text(
          '${course == null ? 'Course' : courseLabel(course!)} · '
          '${classTypeLabel(c.type)}',
        ),
        subtitle: Text(
          ['${c.timeRange}', if (c.location != null) c.location!].join(' · '),
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}
