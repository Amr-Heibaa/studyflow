import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_colors.dart';
import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../models/local_date.dart';
import '../../../courses/presentation/widgets/course_color_contrast.dart';
import '../../../tasks/presentation/widgets/task_labels.dart';
import '../../domain/calendar_events.dart';
import '../../domain/timetable.dart';

const _monthShortNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _weekdayNames = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
  'Sunday',
];

/// "Dec 7".
String shortDateLabel(LocalDate date) =>
    '${_monthShortNames[date.month - 1]} ${date.day}';

/// "Mon".
String shortWeekday(LocalDate date) => isoWeekdayShortNames[date.isoWeekday]!;

/// "Monday, December 7".
String fullDateLabel(LocalDate date) =>
    '${_weekdayNames[date.isoWeekday - 1]}, '
    '${_monthNames[date.month - 1]} ${date.day}';

/// "Dec 7 – Dec 13, 2026" (the year of the week's last day).
String weekRangeLabel(LocalDate weekStart) {
  final end = weekStart.addDays(6);
  return '${shortDateLabel(weekStart)} – ${shortDateLabel(end)}, ${end.year}';
}

/// Main line of an entry.
String calendarEventTitle(CalendarEvent event) => switch (event.kind) {
  CalendarEventKind.academicClass => event.course!.name,
  CalendarEventKind.deadline => event.task!.title,
  CalendarEventKind.studySession => event.task?.title ?? 'Study session',
  CalendarEventKind.busy => 'Busy',
};

/// "Lecture · weekly", "Deadline · overdue", "Study session", …
String calendarEventKindLabel(CalendarEvent event) => switch (event.kind) {
  CalendarEventKind.academicClass =>
    '${classTypeLabel(event.timetableClass!.type)} · weekly',
  CalendarEventKind.deadline => switch (event.state) {
    CalendarEventState.completed => 'Deadline · completed',
    CalendarEventState.overdue => 'Deadline · overdue',
    _ => 'Deadline · ${taskTypeLabel(event.task!.type)}',
  },
  CalendarEventKind.studySession => switch (event.state) {
    CalendarEventState.completed => 'Study · done',
    CalendarEventState.missed => 'Study · missed',
    _ => 'Study session',
  },
  CalendarEventKind.busy => 'Date change',
};

/// Location, course code or what a busy period means.
String calendarEventDetail(CalendarEvent event) => switch (event.kind) {
  CalendarEventKind.academicClass =>
    event.timetableClass!.location ?? 'No location',
  CalendarEventKind.deadline ||
  CalendarEventKind.studySession => courseLabel(event.course!),
  CalendarEventKind.busy => 'Not available to study',
};

/// "10:00–11:30", or "Due 23:59" for a deadline.
String calendarEventTime(CalendarEvent event) =>
    event.kind == CalendarEventKind.deadline
    ? 'Due ${formatClock(event.startMinute)}'
    : '${formatClock(event.startMinute)}–${formatClock(event.endMinute)}';

/// The small coloured symbol of an entry, also used in the legend.
class CalendarEventMark extends StatelessWidget {
  const CalendarEventMark({super.key, required this.kind, this.color});

  final CalendarEventKind kind;

  /// Course colour for classes and sessions; defaults to the primary colour.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tint = color ?? scheme.primary;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 14,
        child: Center(
          child: switch (kind) {
            CalendarEventKind.academicClass => _box(color: tint),
            CalendarEventKind.studySession => _box(
              border: Border.all(color: tint, width: 2.5),
            ),
            CalendarEventKind.deadline => Transform.rotate(
              angle: 0.785398,
              child: _box(size: 9, color: context.studyFlowColors.urgent),
            ),
            CalendarEventKind.busy => _box(
              color: scheme.surfaceContainerHighest,
              border: Border.all(color: scheme.onSurfaceVariant),
            ),
          },
        ),
      ),
    );
  }

  static Widget _box({double size = 12, Color? color, BoxBorder? border}) =>
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          border: border,
          borderRadius: BorderRadius.circular(3),
        ),
      );
}

/// One row of the day list (S13 day view).
class CalendarEventTile extends StatelessWidget {
  const CalendarEventTile({
    super.key,
    required this.event,
    required this.onTap,
  });

  final CalendarEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final course = event.course;
    final overdue = event.state == CalendarEventState.overdue;
    return Card(
      margin: const EdgeInsets.only(bottom: StudyFlowSpacing.listGap),
      child: InkWell(
        key: Key('calendarEvent-${event.kind.name}-${event.sourceId}'),
        borderRadius: BorderRadius.circular(StudyFlowRadius.card),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: StudyFlowSpacing.md,
            vertical: StudyFlowSpacing.md,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 84,
                child: Text(
                  calendarEventTime(event),
                  style: textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              CalendarEventMark(
                kind: event.kind,
                color: course == null ? null : courseColorFromHex(course.color),
              ),
              const SizedBox(width: StudyFlowSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      calendarEventTitle(event),
                      style: textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${calendarEventKindLabel(event)} · '
                      '${calendarEventDetail(event)}',
                      style: textTheme.bodySmall?.copyWith(
                        color: overdue
                            ? context.studyFlowColors.onUrgentTint
                            : scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// What each symbol means (under both views).
class CalendarLegend extends StatelessWidget {
  const CalendarLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    Widget entry(Widget mark, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: StudyFlowSpacing.xs),
        Text(label, style: style),
      ],
    );
    return Wrap(
      spacing: StudyFlowSpacing.md,
      runSpacing: StudyFlowSpacing.xs,
      children: [
        entry(
          const CalendarEventMark(kind: CalendarEventKind.academicClass),
          'Class',
        ),
        entry(
          const CalendarEventMark(kind: CalendarEventKind.studySession),
          'Study session',
        ),
        entry(
          const CalendarEventMark(kind: CalendarEventKind.deadline),
          'Deadline',
        ),
        entry(const CalendarEventMark(kind: CalendarEventKind.busy), 'Busy'),
        entry(
          ExcludeSemantics(
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: context.studyFlowColors.warning,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          'Date change',
        ),
      ],
    );
  }
}
