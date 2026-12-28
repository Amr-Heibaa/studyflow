import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/availability_override.dart';
import '../../../../models/calendar_validation.dart';
import '../../../../models/local_date.dart';
import '../../../../models/minute_range.dart';
import '../../../../models/study_availability.dart';
import '../../providers/availability_providers.dart';
import '../widgets/time_range_editor.dart';
import 'availability_override_screen.dart';

/// S15 — Study Availability (SF-015): the weekly schedule and dated
/// overrides. Opened from Calendar (S13), Planner (S16), Settings (S25) and the
/// set-up card on Home (S05).
class StudyAvailabilityScreen extends StatelessWidget {
  const StudyAvailabilityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: _AvailabilityAppBar(),
        body: TabBarView(children: [WeeklyAvailabilityTab(), OverridesTab()]),
      ),
    );
  }
}

class _AvailabilityAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const _AvailabilityAppBar();

  @override
  Size get preferredSize =>
      const Size.fromHeight(kToolbarHeight + kTextTabBarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: const Text('Study availability'),
      bottom: const TabBar(
        tabs: [
          Tab(text: 'Weekly'),
          Tab(text: 'Date changes'),
        ],
      ),
    );
  }
}

/// Weekly tab: one card per weekday with editable free-time slots. Changes
/// stay local until the student taps Save.
class WeeklyAvailabilityTab extends ConsumerStatefulWidget {
  const WeeklyAvailabilityTab({super.key});

  @override
  ConsumerState<WeeklyAvailabilityTab> createState() =>
      _WeeklyAvailabilityTabState();
}

class _WeeklyAvailabilityTabState extends ConsumerState<WeeklyAvailabilityTab>
    with AutomaticKeepAliveClientMixin {
  /// Edited schedule; null until loaded. Replaced by newer stored data only
  /// while the student has no unsaved changes.
  Map<int, List<MinuteRange>>? _draft;
  StudyAvailability? _saved;

  @override
  bool get wantKeepAlive => true;

  bool get _dirty {
    final draft = _draft;
    final saved = _saved;
    if (draft == null || saved == null) return false;
    for (var day = isoMonday; day <= isoSunday; day++) {
      final a = draft[day] ?? const [];
      final b = saved.slotsFor(day);
      if (a.length != b.length) return true;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return true;
      }
    }
    return false;
  }

  void _adopt(StudyAvailability stored) {
    if (_saved == stored) return;
    if (_draft != null && _dirty) {
      _saved = stored;
      return;
    }
    _saved = stored;
    _draft = {
      for (var day = isoMonday; day <= isoSunday; day++)
        day: stored.slotsFor(day),
    };
  }

  Future<void> _save() async {
    final draft = _draft;
    final saved = _saved;
    if (draft == null || saved == null) return;
    final ok = await ref
        .read(availabilityControllerProvider.notifier)
        .saveWeekly(saved.copyWith(days: draft));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            ok ? 'Weekly availability saved.' : availabilityErrorMessage,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final saving = ref.watch(availabilityControllerProvider).isLoading;
    return ref
        .watch(weeklyAvailabilityProvider)
        .when(
          loading: () => const LoadingView(label: 'Loading availability…'),
          error: (_, _) => ErrorView(
            message: 'Could not load your availability.',
            onRetry: () => ref.invalidate(weeklyAvailabilityOf),
          ),
          data: (stored) {
            _adopt(stored);
            final draft = _draft!;
            final weeklyTotal = [
              for (var day = isoMonday; day <= isoSunday; day++)
                totalMinutes(draft[day] ?? const []),
            ].fold(0, (a, b) => a + b);
            return PopScope(
              canPop: !_dirty,
              onPopInvokedWithResult: (didPop, _) async {
                if (didPop) return;
                final discard = await showConfirmDialog(
                  context,
                  title: 'Discard changes?',
                  message: 'Your weekly availability changes are not saved.',
                  confirmLabel: 'Discard',
                  destructive: true,
                );
                // pop() bypasses PopScope; the draft is dropped with the tab.
                if (discard && context.mounted) Navigator.of(context).pop();
              },
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(
                        StudyFlowSpacing.screenPadding,
                      ),
                      children: [
                        Text(
                          'When can you usually study? The planner only '
                          'schedules sessions inside these times. Your '
                          'classes are left out automatically.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: StudyFlowSpacing.sm),
                        Text(
                          weeklyTotal == 0
                              ? 'No study time yet. Add times so the planner '
                                    'can schedule sessions.'
                              : 'Total: ${formatStudyMinutes(weeklyTotal)} '
                                    'per week',
                          key: const Key('weeklyTotal'),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: StudyFlowSpacing.sectionGap),
                        for (var day = isoMonday; day <= isoSunday; day++)
                          _DayCard(
                            day: day,
                            ranges: draft[day] ?? const [],
                            enabled: !saving,
                            onChanged: (ranges) =>
                                setState(() => draft[day] = ranges),
                          ),
                      ],
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(
                        StudyFlowSpacing.screenPadding,
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          key: const Key('saveWeekly'),
                          onPressed: _dirty && !saving ? _save : null,
                          child: Text(saving ? 'Saving…' : 'Save'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.day,
    required this.ranges,
    required this.enabled,
    required this.onChanged,
  });

  final int day;
  final List<MinuteRange> ranges;
  final bool enabled;
  final ValueChanged<List<MinuteRange>> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = totalMinutes(ranges);
    return Card(
      key: Key('day-$day'),
      margin: const EdgeInsets.only(bottom: StudyFlowSpacing.listGap),
      child: Padding(
        padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isoWeekdayNames[day]!,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(
                  total == 0 ? 'Not available' : formatStudyMinutes(total),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: StudyFlowSpacing.sm),
            TimeRangeListEditor(
              ranges: ranges,
              onChanged: onChanged,
              enabled: enabled,
              emptyLabel: 'No study time',
            ),
          ],
        ),
      ),
    );
  }
}

/// Date-changes tab: upcoming overrides, newest date last, with add/edit.
class OverridesTab extends ConsumerWidget {
  const OverridesTab({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final today = ref.read(calendarTodayProvider);
    final first = DateTime(today.year, today.month, today.day);
    final picked = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: first.add(const Duration(days: overrideWindowDays - 1)),
      initialDate: first,
      // The day marked as today; the default is the phone's.
      currentDate: first,
      helpText: 'Choose a date to change',
    );
    if (picked == null || !context.mounted) return;
    final date = LocalDate.fromDateTime(picked);
    final existing = ref
        .read(upcomingOverridesProvider)
        .value
        ?.where((o) => o.localDate == date)
        .firstOrNull;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            AvailabilityOverrideScreen(date: date, existing: existing),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final body = ref
        .watch(upcomingOverridesProvider)
        .when(
          loading: () => const LoadingView(label: 'Loading date changes…'),
          error: (_, _) => ErrorView(
            message: 'Could not load your date changes.',
            onRetry: () => ref.invalidate(availabilityOverridesOf),
          ),
          data: (overrides) => overrides.isEmpty
              ? EmptyStateView(
                  icon: Icons.event_busy_outlined,
                  title: 'No date changes',
                  message:
                      'Busy on a specific day, or free at different times? '
                      'Add a date change and the planner follows it.',
                  actionLabel: 'Add date change',
                  onAction: () => _add(context, ref),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    StudyFlowSpacing.screenPadding,
                    StudyFlowSpacing.screenPadding,
                    StudyFlowSpacing.screenPadding,
                    96,
                  ),
                  itemCount: overrides.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: StudyFlowSpacing.listGap),
                  itemBuilder: (context, i) =>
                      _OverrideCard(change: overrides[i]),
                ),
        );
    final hasItems = ref.watch(upcomingOverridesProvider).value?.isNotEmpty;
    return Scaffold(
      body: body,
      floatingActionButton: hasItems == true
          ? FloatingActionButton.extended(
              key: const Key('addOverride'),
              onPressed: () => _add(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Add date change'),
            )
          : null,
    );
  }
}

/// "Monday, 15 December 2026" in the device locale.
String formatLocalDate(BuildContext context, LocalDate date) =>
    MaterialLocalizations.of(context)
        .formatFullDate(DateTime(date.year, date.month, date.day));

/// One-line summary of what an override does.
String describeOverride(AvailabilityOverride override) {
  final available = override.availableSlots;
  final parts = <String>[
    if (available == null)
      'Usual times'
    else if (available.isEmpty)
      'Not available all day'
    else
      'Only ${available.join(', ')}',
    if (available?.isEmpty != true && override.blockedSlots.isNotEmpty)
      'busy ${override.blockedSlots.join(', ')}',
  ];
  return parts.join(' · ');
}

class _OverrideCard extends StatelessWidget {
  const _OverrideCard({required this.change});

  final AvailabilityOverride change;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unavailable = change.availableSlots?.isEmpty ?? false;
    return Card(
      key: Key('override-${change.id}'),
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(
          unavailable ? Icons.event_busy_outlined : Icons.edit_calendar,
          color: unavailable
              ? theme.colorScheme.error
              : theme.colorScheme.primary,
        ),
        title: Text(formatLocalDate(context, change.localDate)),
        subtitle: Text(describeOverride(change)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AvailabilityOverrideScreen(
              date: change.localDate,
              existing: change,
            ),
          ),
        ),
      ),
    );
  }
}
