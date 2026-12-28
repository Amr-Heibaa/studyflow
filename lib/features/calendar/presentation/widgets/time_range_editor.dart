import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../models/calendar_validation.dart';
import '../../../../models/minute_range.dart';

/// Full English weekday names by ISO weekday (1 = Monday … 7 = Sunday).
const isoWeekdayNames = <int, String>{
  1: 'Monday',
  2: 'Tuesday',
  3: 'Wednesday',
  4: 'Thursday',
  5: 'Friday',
  6: 'Saturday',
  7: 'Sunday',
};

/// "2 h 30 min", "45 min", "3 h".
String formatStudyMinutes(int minutes) {
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours == 0) return '$rest min';
  return rest == 0 ? '$hours h' : '$hours h $rest min';
}

/// Total minutes covered by already-normalized [ranges].
int totalMinutes(Iterable<MinuteRange> ranges) =>
    ranges.fold(0, (sum, range) => sum + range.durationMinutes);

/// Asks for a start and end time. Returns null when cancelled.
///
/// An end time of 00:00 means midnight at the end of the day (minute 1440),
/// so an evening slot can run until midnight. Ranges never cross midnight.
Future<MinuteRange?> showTimeRangeDialog(
  BuildContext context, {
  MinuteRange? initial,
  String title = 'Add time',
}) => showDialog<MinuteRange>(
  context: context,
  builder: (_) => _TimeRangeDialog(initial: initial, title: title),
);

class _TimeRangeDialog extends StatefulWidget {
  const _TimeRangeDialog({required this.initial, required this.title});

  final MinuteRange? initial;
  final String title;

  @override
  State<_TimeRangeDialog> createState() => _TimeRangeDialogState();
}

class _TimeRangeDialogState extends State<_TimeRangeDialog> {
  late int _start = widget.initial?.startMinute ?? 9 * 60;
  late int _end = widget.initial?.endMinute ?? 11 * 60;

  bool get _valid => _start < _end;

  static TimeOfDay _toTime(int minute) =>
      TimeOfDay(hour: (minute ~/ 60) % 24, minute: minute % 60);

  static String _label(int minute) => minute == minutesPerDay
      ? '24:00 (midnight)'
      : '${(minute ~/ 60).toString().padLeft(2, '0')}:'
            '${(minute % 60).toString().padLeft(2, '0')}';

  Future<void> _pick({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _toTime(start ? _start : _end),
      helpText: start ? 'Start time' : 'End time',
    );
    if (picked == null || !mounted) return;
    var minute = picked.hour * 60 + picked.minute;
    // 00:00 as an end time means the end of the day.
    if (!start && minute == 0) minute = minutesPerDay;
    setState(() => start ? _start = minute : _end = minute);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            key: const Key('rangeStart'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule),
            title: const Text('Start'),
            trailing: Text(_label(_start), style: theme.textTheme.titleMedium),
            onTap: () => _pick(start: true),
          ),
          ListTile(
            key: const Key('rangeEnd'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule_outlined),
            title: const Text('End'),
            trailing: Text(_label(_end), style: theme.textTheme.titleMedium),
            onTap: () => _pick(start: false),
          ),
          if (!_valid)
            Padding(
              padding: const EdgeInsets.only(top: StudyFlowSpacing.sm),
              child: Text(
                'End time must be after the start time.',
                key: const Key('rangeError'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('rangeOk'),
          onPressed: _valid
              ? () => Navigator.of(context).pop(MinuteRange(_start, _end))
              : null,
          child: const Text('OK'),
        ),
      ],
    );
  }
}

/// Edits a list of time ranges as removable chips plus an "add" button.
///
/// The list is always normalized: an added range that overlaps or touches an
/// existing one is merged into it, and the student is told so.
class TimeRangeListEditor extends StatelessWidget {
  const TimeRangeListEditor({
    super.key,
    required this.ranges,
    required this.onChanged,
    this.addLabel = 'Add time',
    this.emptyLabel = 'No times',
    this.enabled = true,
  });

  final List<MinuteRange> ranges;
  final ValueChanged<List<MinuteRange>> onChanged;
  final String addLabel;
  final String emptyLabel;
  final bool enabled;

  Future<void> _add(BuildContext context) async {
    final range = await showTimeRangeDialog(context, title: addLabel);
    if (range == null || !context.mounted) return;
    final merged = MinuteRange.normalize([...ranges, range]);
    onChanged(merged);
    if (merged.length < ranges.length + 1) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Overlapping times were merged into one.'),
          ),
        );
    }
  }

  Future<void> _edit(BuildContext context, MinuteRange old) async {
    final range = await showTimeRangeDialog(
      context,
      initial: old,
      title: 'Edit time',
    );
    if (range == null || !context.mounted) return;
    final others = [...ranges]..remove(old);
    final merged = MinuteRange.normalize([...others, range]);
    onChanged(merged);
    if (merged.length < ranges.length) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Overlapping times were merged into one.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: StudyFlowSpacing.sm,
      runSpacing: StudyFlowSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (ranges.isEmpty)
          Text(
            emptyLabel,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        for (final range in ranges)
          InputChip(
            label: Text('$range'),
            onPressed: enabled ? () => _edit(context, range) : null,
            onDeleted: enabled
                ? () => onChanged([...ranges]..remove(range))
                : null,
            deleteButtonTooltipMessage: 'Remove $range',
            isEnabled: enabled,
          ),
        if (enabled)
          ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: Text(addLabel),
            onPressed: () => _add(context),
          ),
      ],
    );
  }
}
