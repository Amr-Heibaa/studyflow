import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_colors.dart';
import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../models/local_date.dart';
import '../../../courses/presentation/widgets/course_color_contrast.dart';
import '../../domain/calendar_events.dart';
import '../../domain/timetable.dart';
import 'calendar_event_views.dart';

/// S13 week view: seven day columns on an hour grid. Tapping a column opens
/// that day in the day view.
class CalendarWeekGrid extends StatelessWidget {
  const CalendarWeekGrid({
    super.key,
    required this.days,
    required this.today,
    required this.selected,
    required this.nowMinute,
    required this.onOpenDay,
  });

  final List<CalendarDay> days;
  final LocalDate today;
  final LocalDate selected;

  /// Current wall-clock minute in the student's zone (today's "now" line).
  final int nowMinute;
  final ValueChanged<LocalDate> onOpenDay;

  static const _hourHeight = 28.0;
  static const _labelWidth = 32.0;

  /// 08:00–22:00, widened to fit any earlier or later entry.
  ({int startHour, int endHour}) _hours() {
    var start = 8;
    var end = 22;
    for (final day in days) {
      for (final e in day.events) {
        start = math.min(start, e.startMinute ~/ 60);
        end = math.max(
          end,
          (math.max(e.endMinute, e.startMinute + 1) + 59) ~/ 60,
        );
      }
    }
    return (startHour: start, endHour: math.min(end, 24));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final hours = _hours();
    final height = (hours.endHour - hours.startHour) * _hourHeight;
    double top(int minute) =>
        (minute - hours.startHour * 60).clamp(0, height / _hourHeight * 60) /
        60 *
        _hourHeight;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          StudyFlowSpacing.sm,
          StudyFlowSpacing.md,
          StudyFlowSpacing.sm,
          StudyFlowSpacing.md,
        ),
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: _labelWidth),
                for (final day in days)
                  Expanded(
                    child: ExcludeSemantics(
                      child: Column(
                        children: [
                          Text(
                            isoWeekdayShortNames[day.date.isoWeekday]!
                                .substring(0, 1),
                            style: textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            '${day.date.day}',
                            style: textTheme.titleSmall?.copyWith(
                              color: day.date == today ? scheme.primary : null,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(
                            height: 6,
                            child: day.override == null
                                ? null
                                : Container(
                                    width: 6,
                                    decoration: BoxDecoration(
                                      color: context.studyFlowColors.warning,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: StudyFlowSpacing.xs),
            SizedBox(
              height: height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: _labelWidth,
                    child: ExcludeSemantics(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          for (
                            var h = hours.startHour;
                            h < hours.endHour;
                            h += 2
                          )
                            Positioned(
                              top: (h - hours.startHour) * _hourHeight - 6,
                              child: Text(
                                '$h',
                                style: textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  for (final day in days)
                    Expanded(
                      child: _DayColumn(
                        day: day,
                        selected: day.date == selected,
                        nowTop: day.date == today ? top(nowMinute) : null,
                        top: top,
                        onTap: () => onOpenDay(day.date),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.selected,
    required this.nowTop,
    required this.top,
    required this.onTap,
  });

  final CalendarDay day;
  final bool selected;
  final double? nowTop;
  final double Function(int minute) top;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.studyFlowColors;
    final count = day.events.length;
    return Semantics(
      button: true,
      label:
          'Open ${fullDateLabel(day.date)} in day view, '
          '${count == 0 ? 'nothing scheduled' : '$count ${count == 1 ? 'item' : 'items'}'}',
      excludeSemantics: true,
      child: InkWell(
        key: Key('calendarWeekDay-${day.date.toIsoString()}'),
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected
                ? scheme.primaryContainer.withValues(alpha: 0.4)
                : null,
            border: Border(left: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              if (day.isUnavailableAllDay)
                Positioned.fill(child: ColoredBox(color: colors.warningTint)),
              for (final e in day.events)
                if (e.kind != CalendarEventKind.deadline)
                  _block(context, e)
                else if (e.state != CalendarEventState.completed)
                  Positioned(
                    top: math.max(0, top(e.startMinute) - 2),
                    left: 1,
                    right: 1,
                    height: 4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.urgent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              if (nowTop != null)
                Positioned(
                  top: nowTop,
                  left: 0,
                  right: 0,
                  height: 2,
                  child: ColoredBox(color: scheme.primary),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _block(BuildContext context, CalendarEvent e) {
    final scheme = Theme.of(context).colorScheme;
    final y = top(e.startMinute);
    final height = math.max(4.0, top(e.endMinute) - y - 1);
    final course = e.course;
    final color = course == null ? null : courseColorFromHex(course.color);
    final (background, border, foreground) = switch (e.kind) {
      CalendarEventKind.academicClass => (
        color!,
        null,
        courseColorForeground(color),
      ),
      CalendarEventKind.studySession => (
        color!.withValues(alpha: 0.15),
        Border.all(color: color, width: 1.5),
        scheme.onSurface,
      ),
      _ => (
        scheme.surfaceContainerHighest,
        Border.all(color: scheme.outlineVariant),
        scheme.onSurfaceVariant,
      ),
    };
    return Positioned(
      top: y,
      left: 2,
      right: 2,
      height: height,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
        decoration: BoxDecoration(
          color: background,
          border: border,
          borderRadius: BorderRadius.circular(4),
        ),
        child: course == null || height < 14
            ? null
            : Text(
                courseLabel(course),
                maxLines: 2,
                overflow: TextOverflow.clip,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 9,
                  height: 1.1,
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }
}
