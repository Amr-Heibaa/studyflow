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

/// Example: 16:00–16:50.
String slotTimeLabel(TimeSlot slot) {
  final start = slot.start.hour * 60 + slot.start.minute;
  final minutes = slot.end.difference(slot.start).inMinutes;
  return '${formatClock(start)}–${formatClock(start + minutes)}';
}

/// Example: Mon, Dec 14 · 16:00–16:50.
String slotLabel(TimeSlot slot) {
  final date = LocalDate.fromDateTime(slot.start);
  return '${shortWeekday(date)}, ${shortDateLabel(date)} · '
      '${slotTimeLabel(slot)}';
}

/// The status text of a session.
String sessionStatusLabel(PlannerView view, StudySession session) =>
    view.isMissed(session)
    ? 'Missed'
    : switch (session.status) {
        SessionStatus.completed => 'Done',
        SessionStatus.cancelled => 'Cancelled',
        _ => 'Planned',
      };

/// The error message shown to the student.
String plannerErrorMessage(Object? error) => switch (error) {
  InvalidMoveException(:final reason) => reason,
  InvalidUnpinException(:final reason) => reason,
  StaleProposalException(:final message) => message,
  PlannerRepositoryFailure(:final message) => message,
  _ => 'The planner could not complete this. Try again.',
};

/// A small info or warning message.
class PlannerBanner extends StatelessWidget {
  const PlannerBanner(this.message, {super.key, this.isWarning = true});

  final String message;

  /// Warning color, or info color if false.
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

/// One session in the list.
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

  /// The small lines under the title.
  final List<String> lines;

  /// The short label on the right.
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
        // A dot with the course color.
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
