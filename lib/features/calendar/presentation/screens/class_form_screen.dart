import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/calendar_enums.dart';
import '../../../../models/calendar_validation.dart';
import '../../../../models/course.dart';
import '../../../../models/minute_range.dart';
import '../../../../models/timetable_class.dart';
import '../../../courses/providers/course_providers.dart';
import '../../domain/timetable.dart';
import '../../providers/availability_providers.dart';
import '../../providers/timetable_providers.dart';
import '../widgets/time_range_editor.dart';

/// S14 — Add/Edit academic class (SF-014): a weekly lecture, tutorial or lab
/// of one active course, on one weekday, with an optional location.
///
/// Overlaps with other classes are shown while editing and refused on save.
/// One-off classes from the prototype are not offered: the timetable model
/// is weekly only (D-P15).
class ClassFormScreen extends ConsumerStatefulWidget {
  const ClassFormScreen({
    super.key,
    this.existing,
    this.initialDay,
    this.initialCourseId,
  });

  /// The class to edit; null adds a new one.
  final TimetableClass? existing;

  /// Weekday preselected for a new class (1 = Monday … 7 = Sunday).
  final int? initialDay;

  /// Course preselected for a new class (S07).
  final String? initialCourseId;

  @override
  ConsumerState<ClassFormScreen> createState() => _ClassFormScreenState();
}

class _ClassFormScreenState extends ConsumerState<ClassFormScreen> {
  // Fixed when the form opens, so a retried save reuses it. The SF-011
  // generator makes Firestore-style 20-character IDs.
  late final String _id =
      widget.existing?.id ?? ref.read(courseIdGeneratorProvider)();
  late String? _courseId = widget.existing?.courseId ?? widget.initialCourseId;
  late TimetableClassType _type =
      widget.existing?.type ?? TimetableClassType.lecture;
  late int? _day = widget.existing?.dayOfWeek ?? widget.initialDay;
  late MinuteRange _time =
      widget.existing?.timeRange ??
      MinuteRange(
        ClassFormRules.defaultStartMinute,
        ClassFormRules.defaultEndMinute,
      );
  late final _location = TextEditingController(
    text: widget.existing?.location ?? '',
  );

  /// Errors shown after a save attempt.
  var _submitted = false;
  String? _saveError;

  /// Set once the class was saved or deleted, so leaving asks nothing.
  var _done = false;

  bool get _isNew => widget.existing == null;

  @override
  void dispose() {
    _location.dispose();
    super.dispose();
  }

  bool get _dirty {
    final old = widget.existing;
    final location = _location.text.trim();
    if (old == null) {
      return _courseId != widget.initialCourseId ||
          _type != TimetableClassType.lecture ||
          _day != widget.initialDay ||
          _time.startMinute != ClassFormRules.defaultStartMinute ||
          _time.endMinute != ClassFormRules.defaultEndMinute ||
          location.isNotEmpty;
    }
    return _courseId != old.courseId ||
        _type != old.type ||
        _day != old.dayOfWeek ||
        _time != old.timeRange ||
        location != (old.location ?? '');
  }

  /// The class as currently entered, or null while a required field is
  /// missing.
  TimetableClass? _candidate() {
    final courseId = _courseId;
    final day = _day;
    if (courseId == null || day == null) return null;
    final now = ref.read(calendarClockProvider).now().toUtc();
    final location = _location.text.trim();
    return TimetableClass(
      id: _id,
      courseId: courseId,
      type: _type,
      dayOfWeek: day,
      startMinute: _time.startMinute,
      endMinute: _time.endMinute,
      location: location.isEmpty ? null : location,
      createdAt: widget.existing?.createdAt ?? now,
      updatedAt: now,
    );
  }

  String? _conflictText(
    List<TimetableClass> stored,
    Map<String, Course> courses,
  ) {
    final candidate = _candidate();
    if (candidate == null) return null;
    final clash = findClassConflict(
      candidate,
      stored,
      activeCourseIds: ref.watch(activeCourseIdsProvider),
    );
    if (clash == null) return null;
    final course = courses[clash.courseId];
    return describeConflict(
      clash,
      courseName: course == null ? 'another' : courseLabel(course),
      dayName: isoWeekdayNames[clash.dayOfWeek]!,
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimeRangeDialog(
      context,
      initial: _time,
      title: 'Class time',
    );
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _save(Map<String, Course> courses) async {
    setState(() {
      _submitted = true;
      _saveError = null;
    });
    final candidate = _candidate();
    if (candidate == null ||
        ClassFormRules.duration(_time.startMinute, _time.endMinute) != null ||
        ClassFormRules.location(_location.text) != null) {
      return;
    }
    final controller = ref.read(timetableControllerProvider.notifier);
    final result = await controller.save(candidate, isNew: _isNew);
    if (!mounted) return;
    switch (result) {
      case ClassSaveResult.saved:
        final course = courses[candidate.courseId];
        final message = _isNew
            ? '${course == null ? 'Class' : courseLabel(course)} '
                  '${classTypeLabel(candidate.type).toLowerCase()} added · '
                  'every ${isoWeekdayNames[candidate.dayOfWeek]}'
            : 'Class updated';
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
        await _leave();
      case ClassSaveResult.conflict:
        // The banner shows the clash from the stored list.
        setState(() {});
      case ClassSaveResult.failed:
        setState(() => _saveError = timetableErrorMessage);
    }
  }

  Future<void> _delete() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete this class?',
      message: 'It will be removed from every week of your timetable.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final deleted = await ref
        .read(timetableControllerProvider.notifier)
        .delete(_id);
    if (!mounted) return;
    if (!deleted) {
      setState(() => _saveError = timetableErrorMessage);
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Class deleted')));
    await _leave();
  }

  /// Closes the form after a save or delete, once [PopScope] has been
  /// rebuilt to allow it.
  Future<void> _leave() async {
    setState(() => _done = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop();
  }

  Future<bool> _confirmDiscard() => showConfirmDialog(
    context,
    title: 'Discard changes?',
    message: 'This class has not been saved.',
    confirmLabel: 'Discard',
    destructive: true,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final coursesValue = ref.watch(coursesProvider);
    final courses = coursesValue.value ?? const <Course>[];
    final byId = {for (final c in courses) c.id: c};
    final stored = ref.watch(timetableClassesProvider).value ?? const [];
    final saving = ref.watch(timetableControllerProvider).isLoading;
    final conflict = _conflictText(stored, byId);
    final durationError = ClassFormRules.duration(
      _time.startMinute,
      _time.endMinute,
    );
    final noCourses = coursesValue.hasValue && courses.isEmpty;
    // A class whose course was archived can still be edited or deleted.
    final courseChoices = [
      ...courses,
      if (_courseId != null && !byId.containsKey(_courseId)) null,
    ];

    return PopScope(
      canPop: _done || !_dirty || saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? 'Add academic class' : 'Edit academic class'),
          actions: [
            if (!_isNew)
              IconButton(
                key: const Key('deleteClass'),
                tooltip: 'Delete class',
                color: theme.colorScheme.error,
                onPressed: saving ? null : _delete,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
                  children: [
                    if (noCourses)
                      _Banner(
                        key: const Key('classNoCourses'),
                        icon: Icons.info_outline,
                        text:
                            'Classes belong to a course. Add a course in the '
                            'Courses tab first.',
                        color: theme.colorScheme.secondaryContainer,
                        onColor: theme.colorScheme.onSecondaryContainer,
                      ),
                    if (coursesValue.hasError)
                      _Banner(
                        key: const Key('classCoursesError'),
                        icon: Icons.error_outline,
                        text: 'Could not load your courses.',
                        color: theme.colorScheme.errorContainer,
                        onColor: theme.colorScheme.onErrorContainer,
                      ),
                    const _Label('Course'),
                    Wrap(
                      spacing: StudyFlowSpacing.sm,
                      runSpacing: StudyFlowSpacing.sm,
                      children: [
                        for (final course in courseChoices)
                          if (course == null)
                            const ChoiceChip(
                              key: Key('classCourse-archived'),
                              label: Text('Archived course'),
                              selected: true,
                              onSelected: null,
                            )
                          else
                            ChoiceChip(
                              key: Key('classCourse-${course.id}'),
                              avatar: CircleAvatar(
                                radius: 6,
                                backgroundColor: _swatch(course.color),
                              ),
                              label: Text(courseLabel(course)),
                              selected: _courseId == course.id,
                              onSelected: saving
                                  ? null
                                  : (_) =>
                                        setState(() => _courseId = course.id),
                            ),
                      ],
                    ),
                    if (_submitted && _courseId == null)
                      _ErrorText(
                        noCourses ? 'Add a course first.' : 'Choose a course.',
                        key: const Key('classCourseError'),
                      ),
                    const _Label('Class type'),
                    SegmentedButton<TimetableClassType>(
                      key: const Key('classType'),
                      segments: [
                        for (final type in TimetableClassType.values)
                          ButtonSegment(
                            value: type,
                            label: Text(classTypeLabel(type)),
                          ),
                      ],
                      selected: {_type},
                      onSelectionChanged: saving
                          ? null
                          : (selection) =>
                                setState(() => _type = selection.single),
                    ),
                    const _Label('Day of week'),
                    Row(
                      children: [
                        for (final day in weekDays) ...[
                          if (day != weekDays.first)
                            const SizedBox(width: StudyFlowSpacing.xs),
                          Expanded(
                            child: ChoiceChip(
                              key: Key('classDay-$day'),
                              showCheckmark: false,
                              padding: EdgeInsets.zero,
                              labelPadding: EdgeInsets.zero,
                              label: SizedBox(
                                width: double.infinity,
                                child: Text(
                                  isoWeekdayShortNames[day]!,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              selected: _day == day,
                              onSelected: saving
                                  ? null
                                  : (_) => setState(() => _day = day),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: StudyFlowSpacing.xs),
                      child: Text(
                        _day == null
                            ? 'Repeats every week for the semester.'
                            : 'Repeats every ${isoWeekdayNames[_day]} for the '
                                  'semester. Edits apply to every week.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (_submitted && _day == null)
                      const _ErrorText(
                        'Choose a day.',
                        key: Key('classDayError'),
                      ),
                    const _Label('Time'),
                    Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        key: const Key('classTime'),
                        leading: const Icon(Icons.schedule),
                        title: Text('$_time'),
                        subtitle: Text(
                          formatStudyMinutes(_time.durationMinutes),
                        ),
                        trailing: const Icon(Icons.edit_outlined),
                        onTap: saving ? null : _pickTime,
                      ),
                    ),
                    if (durationError != null)
                      _ErrorText(
                        durationError,
                        key: const Key('classTimeError'),
                      ),
                    if (conflict != null) ...[
                      const SizedBox(height: StudyFlowSpacing.md),
                      _Banner(
                        key: const Key('classConflict'),
                        icon: Icons.warning_amber_rounded,
                        text: conflict,
                        color: theme.colorScheme.errorContainer,
                        onColor: theme.colorScheme.onErrorContainer,
                      ),
                    ],
                    const _Label('Location (optional)'),
                    TextField(
                      key: const Key('classLocation'),
                      controller: _location,
                      enabled: !saving,
                      decoration: InputDecoration(
                        hintText: 'e.g. Room 204',
                        errorText: ClassFormRules.location(_location.text),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: StudyFlowSpacing.md),
                    Text(
                      'Saving checks for timetable conflicts. The planner '
                      'keeps study sessions out of class times.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (_saveError case final error?)
                      _ErrorText(error, key: const Key('classSaveError')),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
                child: Row(
                  children: [
                    OutlinedButton(
                      key: const Key('cancelClass'),
                      onPressed: saving
                          ? null
                          : () => Navigator.of(context).maybePop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: StudyFlowSpacing.md),
                    Expanded(
                      child: FilledButton(
                        key: const Key('saveClass'),
                        onPressed: saving || noCourses || conflict != null
                            ? null
                            : () => _save(byId),
                        child: saving
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Save class'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `#RRGGBB` course colour as a [Color].
Color _swatch(String hex) =>
    Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(
      top: StudyFlowSpacing.lg,
      bottom: StudyFlowSpacing.sm,
    ),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: StudyFlowSpacing.xs),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.error,
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
    required this.onColor,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: StudyFlowSpacing.sm),
    color: color,
    child: Padding(
      padding: const EdgeInsets.all(StudyFlowSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: onColor),
          const SizedBox(width: StudyFlowSpacing.md),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: onColor),
            ),
          ),
        ],
      ),
    ),
  );
}
