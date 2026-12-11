import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/availability_override.dart';
import '../../../../models/local_date.dart';
import '../../../../models/minute_range.dart';
import '../../providers/availability_providers.dart';
import '../widgets/time_range_editor.dart';
import 'study_availability_screen.dart' show formatLocalDate;

/// What a date change does to the weekly schedule on that date.
enum OverrideMode {
  /// Keep the weekly times (`availableSlots == null`); only busy times apply.
  usual,

  /// Replace the weekly times with different ones.
  different,

  /// Not available at all (`availableSlots == []`).
  unavailable,
}

/// Adds or edits the date change for [date] (part of S15).
class AvailabilityOverrideScreen extends ConsumerStatefulWidget {
  const AvailabilityOverrideScreen({
    super.key,
    required this.date,
    this.existing,
  });

  final LocalDate date;

  /// The stored change for [date], if there is one.
  final AvailabilityOverride? existing;

  @override
  ConsumerState<AvailabilityOverrideScreen> createState() =>
      _AvailabilityOverrideScreenState();
}

class _AvailabilityOverrideScreenState
    extends ConsumerState<AvailabilityOverrideScreen> {
  late OverrideMode _mode;
  late List<MinuteRange> _available;
  late List<MinuteRange> _blocked;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final slots = existing?.availableSlots;
    _mode = slots == null
        ? OverrideMode.usual
        : slots.isEmpty
        ? OverrideMode.unavailable
        : OverrideMode.different;
    _available = slots ?? const [];
    _blocked = existing?.blockedSlots ?? const [];
  }

  /// The override to save, or null with [_error] set when it is invalid.
  AvailabilityOverride? _build() {
    switch (_mode) {
      case OverrideMode.different when _available.isEmpty:
        _error = 'Add at least one time, or choose "Not available".';
        return null;
      case OverrideMode.usual when _blocked.isEmpty:
        _error =
            'Nothing changes on this date. Add a busy time, or choose '
            'different times.';
        return null;
      default:
        _error = null;
    }
    return AvailabilityOverride(
      localDate: widget.date,
      availableSlots: switch (_mode) {
        OverrideMode.usual => null,
        OverrideMode.unavailable => const [],
        OverrideMode.different => _available,
      },
      blockedSlots: _mode == OverrideMode.unavailable ? const [] : _blocked,
      updatedAt: ref.read(calendarClockProvider).now(),
    );
  }

  Future<void> _save() async {
    final override = _build();
    if (override == null) {
      setState(() {});
      return;
    }
    final ok = await ref
        .read(availabilityControllerProvider.notifier)
        .saveOverride(override);
    if (!mounted) return;
    _report(ok ? 'Date change saved.' : availabilityErrorMessage);
    if (ok) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Remove date change?',
      message: 'Your usual weekly times apply again on this date.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final ok = await ref
        .read(availabilityControllerProvider.notifier)
        .deleteOverride(widget.date);
    if (!mounted) return;
    _report(ok ? 'Date change removed.' : availabilityErrorMessage);
    if (ok) Navigator.of(context).pop();
  }

  void _report(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final saving = ref.watch(availabilityControllerProvider).isLoading;
    final weekly = ref
        .watch(weeklyAvailabilityProvider)
        .value
        ?.slotsOn(widget.date);
    final dayName = isoWeekdayNames[widget.date.isoWeekday]!;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing == null ? 'Add date change' : 'Edit date change',
        ),
        actions: [
          if (widget.existing != null)
            IconButton(
              key: const Key('deleteOverride'),
              tooltip: 'Remove date change',
              onPressed: saving ? null : _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
        children: [
          Text(
            formatLocalDate(context, widget.date),
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: StudyFlowSpacing.lg),
          SegmentedButton<OverrideMode>(
            key: const Key('overrideMode'),
            segments: const [
              ButtonSegment(
                value: OverrideMode.usual,
                label: Text('Usual'),
                icon: Icon(Icons.repeat),
              ),
              ButtonSegment(
                value: OverrideMode.different,
                label: Text('Different'),
                icon: Icon(Icons.edit_calendar),
              ),
              ButtonSegment(
                value: OverrideMode.unavailable,
                label: Text('Not available'),
                icon: Icon(Icons.event_busy_outlined),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: saving
                ? null
                : (selection) => setState(() {
                    _mode = selection.single;
                    _error = null;
                  }),
          ),
          const SizedBox(height: StudyFlowSpacing.sectionGap),
          switch (_mode) {
            OverrideMode.usual => _Section(
              title: 'Usual $dayName times',
              child: Text(
                weekly == null || weekly.isEmpty
                    ? 'No study time on ${dayName}s.'
                    : weekly.join(', '),
                key: const Key('usualTimes'),
              ),
            ),
            OverrideMode.different => _Section(
              title: 'Study times on this date',
              subtitle: 'These replace your usual $dayName times.',
              child: TimeRangeListEditor(
                key: const Key('availableEditor'),
                ranges: _available,
                enabled: !saving,
                emptyLabel: 'No times yet',
                onChanged: (ranges) => setState(() {
                  _available = ranges;
                  _error = null;
                }),
              ),
            ),
            OverrideMode.unavailable => _Section(
              title: 'Not available',
              child: Text(
                'No study sessions are planned on this date.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          },
          if (_mode != OverrideMode.unavailable) ...[
            const SizedBox(height: StudyFlowSpacing.sectionGap),
            _Section(
              title: 'Busy times',
              subtitle: 'Appointments or plans. No study is planned then.',
              child: TimeRangeListEditor(
                key: const Key('blockedEditor'),
                ranges: _blocked,
                enabled: !saving,
                addLabel: 'Add busy time',
                emptyLabel: 'None',
                onChanged: (ranges) => setState(() {
                  _blocked = ranges;
                  _error = null;
                }),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: StudyFlowSpacing.lg),
            Text(
              _error!,
              key: const Key('overrideError'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
          child: FilledButton(
            key: const Key('saveOverride'),
            onPressed: saving ? null : _save,
            child: Text(saving ? 'Saving…' : 'Save'),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.subtitle, required this.child});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleMedium),
        if (subtitle != null) ...[
          const SizedBox(height: StudyFlowSpacing.xs),
          Text(
            subtitle!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: StudyFlowSpacing.sm),
        child,
      ],
    );
  }
}
