import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_colors.dart';
import '../../../../core/theme/studyflow_tokens.dart';
import '../../providers/dashboard_providers.dart';

/// First steps of a new account. Hidden once they are all done, and while they
/// are unknown: the sections below already report loading and errors.
class DashboardSetupCard extends ConsumerWidget {
  const DashboardSetupCard({
    super.key,
    required this.onAddCourse,
    required this.onAddClass,
    required this.onSetAvailability,
    required this.onAddTask,
  });

  final VoidCallback onAddCourse;
  final VoidCallback onAddClass;
  final VoidCallback onSetAvailability;
  final VoidCallback? onAddTask;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final setup = ref.watch(dashboardSetupProvider).value;
    if (setup == null || setup.isDone) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;
    Widget step(String key, String label, bool isDone, VoidCallback? onTap) =>
        ListTile(
          key: Key('setup-$key'),
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            isDone ? Icons.check_circle : Icons.radio_button_unchecked,
            color: isDone ? context.studyFlowColors.success : null,
            semanticLabel: isDone ? 'Done' : 'To do',
          ),
          title: Text(label),
          trailing: isDone ? null : const Icon(Icons.chevron_right),
          onTap: isDone ? null : onTap,
        );
    return Padding(
      padding: const EdgeInsets.only(top: StudyFlowSpacing.sectionGap),
      child: Card(
        key: const Key('dashboardSetup'),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('Set up StudyFlow', style: textTheme.titleMedium),
              ),
              Text(
                '${setup.doneCount} of ${DashboardSetup.stepCount} done',
                style: textTheme.bodySmall,
              ),
              step('course', 'Add your courses', setup.hasCourse, onAddCourse),
              step(
                'class',
                'Add your class timetable',
                setup.hasClass,
                onAddClass,
              ),
              step(
                'availability',
                'Set your study availability',
                setup.hasStudyTime,
                onSetAvailability,
              ),
              step('task', 'Add your first task', setup.hasTask, onAddTask),
            ],
          ),
        ),
      ),
    );
  }
}
