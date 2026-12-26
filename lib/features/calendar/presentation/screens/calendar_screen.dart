import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_colors.dart';
import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/utils/time_zone_converter.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/local_date.dart';
import '../../../../models/study_session.dart';
import '../../../courses/providers/course_providers.dart';
import '../../../profile/presentation/widgets/profile_button.dart';
import '../../../profile/providers/profile_providers.dart';
import '../../../tasks/presentation/screens/task_details_screen.dart';
import '../../../tasks/providers/task_providers.dart';
import '../../domain/calendar_events.dart';
import '../../providers/availability_providers.dart';
import '../../providers/calendar_providers.dart';
import '../../providers/timetable_providers.dart';
import '../widgets/calendar_event_views.dart';
import '../widgets/calendar_week_grid.dart';
import 'availability_override_screen.dart';
import 'class_form_screen.dart';
import 'study_availability_screen.dart';
import 'timetable_screen.dart';

/// S13 Calendar (SF-016): day list and week grid of classes, deadlines,
/// study sessions and busy periods, placed in the student's profile time zone.
/// It reads the existing streams only; tapping an entry opens its own screen.
class CalendarScreen extends ConsumerWidget {
  const CalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zone = ref.watch(calendarTimeZoneProvider);
    final selectedDay =
        ref.watch(calendarViewProvider).selected ??
        zone.whenOrNull(
          data: (id) => todayIn(ref.watch(calendarClockProvider).now(), id),
        );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: [
          IconButton(
            key: const Key('calendarOpenTimetable'),
            tooltip: 'Timetable',
            icon: const Icon(Icons.view_list_outlined),
            onPressed: () => _push(context, const TimetableScreen()),
          ),
          IconButton(
            key: const Key('calendarOpenAvailability'),
            tooltip: 'Study availability',
            icon: const Icon(Icons.schedule_outlined),
            onPressed: () => _push(context, const StudyAvailabilityScreen()),
          ),
          IconButton(
            key: const Key('calendarAddClass'),
            tooltip: 'Add class',
            icon: const Icon(Icons.add),
            onPressed: () => _push(
              context,
              ClassFormScreen(initialDay: selectedDay?.isoWeekday),
            ),
          ),
          const ProfileButton(),
        ],
      ),
      body: zone.when(
        loading: () => const LoadingView(label: 'Loading calendar…'),
        error: (_, _) => ErrorView(
          message: 'Could not load your profile time zone.',
          onRetry: () => ref.invalidate(studentProfileProvider),
        ),
        data: (zoneId) => _CalendarBody(timeZoneId: zoneId),
      ),
    );
  }
}

Future<void> _push(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

class _CalendarBody extends ConsumerWidget {
  const _CalendarBody({required this.timeZoneId});

  final String timeZoneId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(calendarViewProvider);
    final controller = ref.read(calendarViewProvider.notifier);
    final now = ref.watch(calendarClockProvider).now();
    final localNow = TimeZoneConverter.utcToLocal(now, timeZoneId);
    final today = LocalDate.fromDateTime(localNow);
    final selected = view.selected ?? today;
    final weekStart = weekStartOf(selected);
    final isThisWeek = weekStart == weekStartOf(today);
    final week = ref.watch(calendarWeekProvider(weekStart));
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
      children: [
        Row(
          children: [
            Expanded(
              child: SegmentedButton<CalendarViewMode>(
                key: const Key('calendarViewMode'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: CalendarViewMode.day,
                    label: Text('Day'),
                  ),
                  ButtonSegment(
                    value: CalendarViewMode.week,
                    label: Text('Week'),
                  ),
                ],
                selected: {view.mode},
                onSelectionChanged: (modes) => controller.setMode(modes.single),
              ),
            ),
            IconButton(
              key: const Key('calendarPreviousWeek'),
              tooltip: 'Previous week',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => controller.shiftWeeks(selected, -1),
            ),
            IconButton(
              key: const Key('calendarNextWeek'),
              tooltip: 'Next week',
              icon: const Icon(Icons.chevron_right),
              onPressed: () => controller.shiftWeeks(selected, 1),
            ),
          ],
        ),
        const SizedBox(height: StudyFlowSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                '${weekRangeLabel(weekStart)}'
                '${isThisWeek ? ' · this week' : ''}',
                key: const Key('calendarWeekRange'),
                style: textTheme.titleSmall,
              ),
            ),
            if (selected != today)
              TextButton(
                key: const Key('calendarToday'),
                onPressed: controller.showToday,
                child: const Text('Today'),
              ),
          ],
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        ...week.when(
          loading: () => const [
            SizedBox(
              height: 240,
              child: LoadingView(label: 'Loading calendar…'),
            ),
          ],
          error: (_, _) => [
            SizedBox(
              height: 320,
              child: ErrorView(
                message: 'Could not load your calendar.',
                onRetry: () {
                  ref.invalidate(coursesProvider);
                  ref.invalidate(timetableClassesProvider);
                  ref.invalidate(tasksProvider);
                  ref.invalidate(calendarOverridesProvider(weekStart));
                  ref.invalidate(
                    calendarSessionsProvider(sessionWindowFor(weekStart)),
                  );
                },
              ),
            ),
          ],
          data: (days) => switch (view.mode) {
            CalendarViewMode.day => _dayView(
              context,
              ref,
              days,
              today,
              selected,
            ),
            CalendarViewMode.week => [
              CalendarWeekGrid(
                days: days,
                today: today,
                selected: selected,
                nowMinute: localNow.hour * 60 + localNow.minute,
                onOpenDay: (date) =>
                    controller.select(date, mode: CalendarViewMode.day),
              ),
            ],
          },
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        const CalendarLegend(),
      ],
    );
  }

  List<Widget> _dayView(
    BuildContext context,
    WidgetRef ref,
    List<CalendarDay> days,
    LocalDate today,
    LocalDate selected,
  ) {
    final day = days.firstWhere((d) => d.date == selected);
    return [
      Row(
        children: [
          for (final d in days)
            Expanded(
              child: _DayChip(
                day: d,
                isToday: d.date == today,
                isSelected: d.date == selected,
                onTap: () =>
                    ref.read(calendarViewProvider.notifier).select(d.date),
              ),
            ),
        ],
      ),
      const SizedBox(height: StudyFlowSpacing.md),
      Text(
        fullDateLabel(selected),
        key: const Key('calendarSelectedDay'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: StudyFlowSpacing.sm),
      if (day.override != null) ...[
        _OverrideBanner(day: day),
        const SizedBox(height: StudyFlowSpacing.sm),
      ],
      if (day.events.isEmpty && day.override == null)
        const SizedBox(
          height: 260,
          child: EmptyStateView(
            icon: Icons.event_available_outlined,
            title: 'Nothing scheduled',
            message: 'No classes, deadlines or study sessions on this day.',
          ),
        )
      else
        for (final event in day.events)
          CalendarEventTile(event: event, onTap: () => _open(context, event)),
    ];
  }

  void _open(BuildContext context, CalendarEvent event) {
    switch (event.kind) {
      case CalendarEventKind.academicClass:
        _push(context, ClassFormScreen(existing: event.timetableClass));
      case CalendarEventKind.deadline:
        _push(
          context,
          TaskDetailsScreen(taskId: event.task!.id, timeZoneId: timeZoneId),
        );
      case CalendarEventKind.busy:
        _push(
          context,
          AvailabilityOverrideScreen(
            date: event.date,
            existing: event.override,
          ),
        );
      case CalendarEventKind.studySession:
        showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (_) => _SessionSheet(event: event),
        );
    }
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.day,
    required this.isToday,
    required this.isSelected,
    required this.onTap,
  });

  final CalendarDay day;
  final bool isToday;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final count = day.events.length;
    final foreground = isSelected ? scheme.onPrimaryContainer : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Semantics(
        button: true,
        selected: isSelected,
        label:
            '${fullDateLabel(day.date)}${isToday ? ', today' : ''}, '
            '${count == 0 ? 'nothing scheduled' : '$count ${count == 1 ? 'item' : 'items'}'}',
        excludeSemantics: true,
        child: Material(
          color: isSelected ? scheme.primaryContainer : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
            side: BorderSide(
              color: isToday ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: InkWell(
            key: Key('calendarDay-${day.date.toIsoString()}'),
            borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    shortWeekday(day.date),
                    style: textTheme.labelSmall?.copyWith(color: foreground),
                  ),
                  Text(
                    '${day.date.day}',
                    style: textTheme.titleMedium?.copyWith(
                      color: foreground ?? (isToday ? scheme.primary : null),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(
                    height: 8,
                    child: count == 0 && day.override == null
                        ? null
                        : Container(
                            width: 6,
                            decoration: BoxDecoration(
                              color: day.override == null
                                  ? scheme.primary
                                  : context.studyFlowColors.warning,
                              shape: BoxShape.circle,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OverrideBanner extends StatelessWidget {
  const _OverrideBanner({required this.day});

  final CalendarDay day;

  @override
  Widget build(BuildContext context) {
    final colors = context.studyFlowColors;
    final override = day.override!;
    final message = day.isUnavailableAllDay
        ? 'Not available to study this day (date change). '
              'No study sessions are planned.'
        : day.hasDifferentTimes
        ? 'Different study times this day: '
              '${override.availableSlots!.join(', ')}.'
        : 'Busy times added for this day (date change).';
    return Material(
      key: const Key('calendarOverrideBanner'),
      color: colors.warningTint,
      borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
      child: InkWell(
        borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
        onTap: () => _push(
          context,
          AvailabilityOverrideScreen(date: day.date, existing: override),
        ),
        child: Padding(
          padding: const EdgeInsets.all(StudyFlowSpacing.md),
          child: Row(
            children: [
              Icon(Icons.event_busy_outlined, color: colors.onWarningTint),
              const SizedBox(width: StudyFlowSpacing.md),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.onWarningTint),
                ),
              ),
              Icon(Icons.chevron_right, color: colors.onWarningTint),
            ],
          ),
        ),
      ),
    );
  }
}

/// Read-only session details until the planner's S18 (SF-025/SF-028) adds
/// moving, the focus timer and logging.
class _SessionSheet extends StatelessWidget {
  const _SessionSheet({required this.event});

  final CalendarEvent event;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final session = event.session!;
    final status = switch (session.status) {
      SessionStatus.completed => 'Done',
      SessionStatus.missed => 'Missed',
      SessionStatus.cancelled => 'Cancelled',
      SessionStatus.planned =>
        event.state == CalendarEventState.missed ? 'Missed' : 'Planned',
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          StudyFlowSpacing.screenPadding,
          0,
          StudyFlowSpacing.screenPadding,
          StudyFlowSpacing.xl,
        ),
        child: Column(
          key: const Key('calendarSessionSheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(calendarEventTitle(event), style: textTheme.titleLarge),
            const SizedBox(height: StudyFlowSpacing.sm),
            Text(
              '${fullDateLabel(event.date)} · ${calendarEventTime(event)}',
              style: textTheme.bodyMedium,
            ),
            Text(
              '${calendarEventDetail(event)} · ${session.plannedMinutes} min · '
              '$status',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: StudyFlowSpacing.md),
            Text(
              'Moving a session, the focus timer and logging study time '
              'arrive with the planner screens.',
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
