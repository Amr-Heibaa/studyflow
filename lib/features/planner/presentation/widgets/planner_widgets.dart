import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_colors.dart';
import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../models/models.dart';
import '../../../calendar/domain/calendar_events.dart' show formatClock;
import '../../../calendar/presentation/widgets/calendar_event_views.dart';
import '../../../courses/presentation/widgets/course_color_contrast.dart';
import '../../data/planner_repository_failure.dart';
import '../../domain/planner_repository.dart';
import '../../domain/time_slot.dart';
import '../../providers/planner_view_provider.dart';

/// "16:00–16:50" ("24:00" for a session that ends at midnight).
String slotTimeLabel(TimeSlot slot) {
  final start = slot.start.hour * 60 + slot.start.minute;
  final minutes = slot.end.difference(slot.start).inMinutes;
  return '${formatClock(start)}–${formatClock(start + minutes)}';
}

/// "Mon, Dec 14 · 16:00–16:50".
String slotLabel(TimeSlot slot) {
  final date = LocalDate.fromDateTime(slot.start);
  return '${shortWeekday(date)}, ${shortDateLabel(date)} · '
      '${slotTimeLabel(slot)}';
}

String sessionStatusLabel(PlannerView view, StudySession session) =>
    view.isMissed(session)
    ? 'Missed'
    : switch (session.status) {
        SessionStatus.completed => 'Done',
        SessionStatus.cancelled => 'Cancelled',
        _ => 'Planned',
      };

/// The planner's own safe messages; anything else gets a general one.
String plannerErrorMessage(Object? error) => switch (error) {
  InvalidMoveException(:final reason) => reason,
  InvalidUnpinException(:final reason) => reason,
  StaleProposalException(:final message) => message,
  PlannerRepositoryFailure(:final message) => message,
  _ => 'The planner could not complete this. Try again.',
};

/// A short tinted message: information, or a warning.
class PlannerBanner extends StatelessWidget {
  const PlannerBanner(this.message, {super.key, this.isWarning = true});

  final String message;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.studyFlowColors;
    final foreground = isWarning
        ? colors.onWarningTint
        : scheme.onPrimaryContainer;
    return Container(
      margin: const EdgeInsets.only(bottom: StudyFlowSpacing.md),
      padding: const EdgeInsets.all(StudyFlowSpacing.md),
      decoration: BoxDecoration(
        color: isWarning ? colors.warningTint : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
      ),
      child: Row(
        children: [
          Icon(
            isWarning ? Icons.warning_amber : Icons.info_outline,
            color: foreground,
          ),
          const SizedBox(width: StudyFlowSpacing.md),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}

/// One session row, used by the day list (S16) and the review (S17).
class PlannerSessionTile extends StatelessWidget {
  const PlannerSessionTile({
    super.key,
    required this.course,
    required this.title,
    required this.lines,
    required this.badge,
    this.onTap,
  });

  final Course? course;
  final String title;
  final List<String> lines;
  final String badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: StudyFlowSpacing.listGap),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          radius: 6,
          backgroundColor: course == null
              ? scheme.outline
              : courseColorFromHex(course!.color),
        ),
        minLeadingWidth: 12,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(lines.join('\n'), style: textTheme.bodySmall),
        trailing: Text(badge, style: textTheme.labelMedium),
      ),
    );
  }
}
