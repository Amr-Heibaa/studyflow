import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_colors.dart';
import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/utils/time_zone_converter.dart';
import '../../../../models/academic_enums.dart';
import '../../../../models/academic_task.dart';
import 'task_labels.dart';

class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.courseName,
    required this.timeZoneId,
    required this.now,
    required this.onTap,
  });

  final AcademicTask task;
  final String courseName;
  final String timeZoneId;
  final DateTime now;
  final VoidCallback onTap;

  // Displays a task summary and its status.
  @override
  Widget build(BuildContext context) {
    DateTime? localDeadline;
    try {
      localDeadline = TimeZoneConverter.utcToLocal(task.deadline, timeZoneId);
    } on TimeZoneConversionException {
      localDeadline = null;
    }
    final overdue = task.isOverdueAt(now);
    final colors = context.studyFlowColors;
    final statusTextColor = switch (task.status) {
      AcademicTaskStatus.completed => colors.onSuccessTint,
      AcademicTaskStatus.inProgress when overdue => colors.onUrgentTint,
      AcademicTaskStatus.inProgress => Theme.of(context).colorScheme.primary,
      AcademicTaskStatus.pending when overdue => colors.onUrgentTint,
      AcademicTaskStatus.pending => Theme.of(
        context,
      ).colorScheme.onSurfaceVariant,
    };
    final statusIconColor = switch (task.status) {
      AcademicTaskStatus.completed => colors.success,
      AcademicTaskStatus.inProgress when overdue => colors.urgent,
      AcademicTaskStatus.inProgress => Theme.of(context).colorScheme.primary,
      AcademicTaskStatus.pending when overdue => colors.urgent,
      AcademicTaskStatus.pending => Theme.of(
        context,
      ).colorScheme.onSurfaceVariant,
    };
    final deadlineLabel = localDeadline == null
        ? 'Deadline unavailable — update profile time zone'
        : '${MaterialLocalizations.of(context).formatMediumDate(DateTime(localDeadline.year, localDeadline.month, localDeadline.day))} · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay(hour: localDeadline.hour, minute: localDeadline.minute))}';

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(StudyFlowSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: StudyFlowSpacing.sm),
                  Icon(Icons.chevron_right, color: statusIconColor),
                ],
              ),
              const SizedBox(height: StudyFlowSpacing.xs),
              Text(
                courseName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: StudyFlowSpacing.sm),
              Wrap(
                spacing: StudyFlowSpacing.sm,
                runSpacing: StudyFlowSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Meta(
                    icon: Icons.category_outlined,
                    label: taskTypeLabel(task.type),
                  ),
                  _Meta(
                    icon: Icons.flag_outlined,
                    label: taskPriorityLabel(task.priority),
                  ),
                  _Meta(
                    icon: Icons.schedule,
                    label:
                        '${task.remainingMinutes}/${task.estimatedMinutes} min',
                  ),
                ],
              ),
              const SizedBox(height: StudyFlowSpacing.sm),
              Row(
                children: [
                  Icon(Icons.event_outlined, size: 18, color: statusIconColor),
                  const SizedBox(width: StudyFlowSpacing.xs),
                  Expanded(
                    child: Text(
                      deadlineLabel,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: statusTextColor),
                    ),
                  ),
                  Text(
                    overdue ? 'Overdue' : taskStatusLabel(task.status),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: statusTextColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        icon,
        size: 16,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      const SizedBox(width: StudyFlowSpacing.xs),
      Flexible(
        child: Text(
          label,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ],
  );
}
