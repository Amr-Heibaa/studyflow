import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_colors.dart';
import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/utils/time_zone_converter.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/academic_enums.dart';
import '../../../../models/course.dart';
import '../../../auth/providers/auth_providers.dart';
import '../../../courses/providers/course_providers.dart';
import '../../../profile/providers/profile_providers.dart';
import '../../../tasks/data/task_repository_failure.dart';
import '../../../tasks/domain/task_form_input.dart';
import '../../../tasks/presentation/widgets/task_labels.dart';
import '../../../tasks/providers/task_providers.dart';
import '../../domain/announcement_parser.dart';
import '../../providers/task_review_providers.dart';

/// S20 — review, correct and confirm the one task read from an announcement
/// (SF-021). Pops `true` once the task is saved.
///
/// Everything stays in memory until the student confirms. The draft belongs
/// to the account that scanned it and closes when the account changes.
class ExtractedTaskReviewScreen extends ConsumerStatefulWidget {
  const ExtractedTaskReviewScreen({super.key, required this.recognizedText});

  final String recognizedText;

  @override
  ConsumerState<ExtractedTaskReviewScreen> createState() =>
      _ExtractedTaskReviewScreenState();
}

class _ExtractedTaskReviewScreenState
    extends ConsumerState<ExtractedTaskReviewScreen> {
  late final String? _owner;

  /// Parsed once, so later course changes never undo the student's edits.
  ParsedAnnouncement? _parsed;

  @override
  void initState() {
    super.initState();
    _owner = ref.read(currentUidProvider);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(currentUidProvider, (_, uid) {
      if (uid == _owner) return;
      // Also closes an open picker or dialog of the draft.
      Navigator.of(context).popUntil((route) => route.isFirst);
    });
    if (ref.watch(currentUidProvider) != _owner) return const Scaffold();

    final courses = ref.watch(coursesProvider);
    final profile = ref.watch(studentProfileProvider);
    final courseList = courses.value;
    final timeZone = profile.value?.timeZone;
    if (courseList != null && timeZone != null) {
      return _ReviewForm(
        parsed: _parsed ??= parseAnnouncement(
          widget.recognizedText,
          courses: courseList,
        ),
        recognizedText: widget.recognizedText,
        courses: courseList,
        timeZoneId: timeZone,
      );
    }
    final failed =
        courses.hasError ||
        profile.hasError ||
        (profile.hasValue && timeZone == null);
    return Scaffold(
      appBar: AppBar(title: const Text('Review extracted task')),
      body: failed
          ? ErrorView(
              message: 'Could not load your courses and profile.',
              onRetry: () {
                ref.invalidate(coursesProvider);
                ref.invalidate(studentProfileProvider);
              },
            )
          : const LoadingView(label: 'Reading the announcement…'),
    );
  }
}

class _ReviewForm extends ConsumerStatefulWidget {
  const _ReviewForm({
    required this.parsed,
    required this.recognizedText,
    required this.courses,
    required this.timeZoneId,
  });

  final ParsedAnnouncement parsed;
  final String recognizedText;
  final List<Course> courses;
  final String timeZoneId;

  @override
  ConsumerState<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends ConsumerState<_ReviewForm> {
  late final _title = TextEditingController(text: _parsed.title.value);
  late final _description = TextEditingController(
    text: _parsed.description.value,
  );
  final _estimate = TextEditingController();
  late String? _courseId = _parsed.courseId.value;
  late AcademicTaskType? _type = _parsed.type.value;
  late DateTime? _date = switch (_parsed.date.value) {
    final date? => DateTime(date.year, date.month, date.day),
    null => null,
  };
  late int? _minuteOfDay = _parsed.minuteOfDay.value;
  AcademicTaskPriority? _priority;
  bool _reviewed = false;

  /// Errors are shown after the first attempt to save.
  bool _submitted = false;
  final _errorKeys = {
    for (final field in _fieldOrder) field: GlobalKey(debugLabel: field),
  };

  static const _fieldOrder = [
    'title', 'courseId', 'type', 'deadline', //
    'estimatedMinutes', 'priority', 'reviewed',
  ];

  ParsedAnnouncement get _parsed => widget.parsed;

  @override
  void initState() {
    super.initState();
    for (final controller in [_title, _description, _estimate]) {
      controller.addListener(_refresh);
    }
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _estimate.dispose();
    super.dispose();
  }

  /// The chosen course, unless it was archived in the meantime.
  String? get _activeCourseId =>
      widget.courses.any((course) => course.id == _courseId) ? _courseId : null;

  /// Type and priority have no "not chosen" value in the shared input;
  /// [_errors] rejects them first, so the stand-ins are never saved.
  TaskFormInput get _input => TaskFormInput(
    courseId: _activeCourseId ?? '',
    title: _title.text,
    description: _description.text,
    type: _type ?? AcademicTaskType.other,
    deadlineDate: _date,
    deadlineHour: _minuteOfDay == null ? null : _minuteOfDay! ~/ 60,
    deadlineMinute: _minuteOfDay == null ? null : _minuteOfDay! % 60,
    timeZoneId: widget.timeZoneId,
    priority: _priority ?? AcademicTaskPriority.medium,
    estimatedMinutes: _estimate.text,
    status: AcademicTaskStatus.pending,
  );

  Map<String, String> get _errors => {
    ..._input.validate(),
    if (_type == null) 'type': 'Choose the task type.',
    if (_priority == null) 'priority': 'Choose a priority.',
    if (!_reviewed) 'reviewed': 'Confirm that you have reviewed the details.',
  };

  @override
  Widget build(BuildContext context) {
    final save = ref.watch(taskReviewControllerProvider);
    final saving = save.isLoading;
    final allErrors = _errors;
    final errors = _submitted ? allErrors : const <String, String>{};
    final textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !saving) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Discard and go back',
            onPressed: saving ? null : _confirmDiscard,
            icon: const Icon(Icons.close),
          ),
          title: const Text('Review extracted task'),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: StudyFlowSpacing.sectionGap,
              children: [
                const _Banner(
                  icon: Icons.fact_check_outlined,
                  text:
                      'Check every field. Nothing is saved until you confirm. '
                      'Missing details are highlighted — StudyFlow never '
                      'guesses them.',
                ),
                if (_parsed.hasMultipleTasks) _taskChoices(saving),
                _titleField(saving, errors),
                _courseField(saving, errors),
                _typeField(saving, errors),
                _deadlineField(saving, allErrors, errors),
                _descriptionField(saving),
                _estimateField(saving, errors),
                _priorityField(saving, errors),
                _recognizedText(textTheme),
                _reviewedField(saving, errors),
                Text(
                  'The scanned image has been discarded. Only the fields above '
                  'will be saved.',
                  style: textTheme.bodySmall,
                ),
                if (save.error case final TaskRepositoryFailure failure)
                  _Banner(
                    key: const Key('reviewSaveError'),
                    icon: Icons.error_outline,
                    urgent: true,
                    text: _saveMessage(failure),
                  ),
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  spacing: StudyFlowSpacing.sm,
                  overflowSpacing: StudyFlowSpacing.sm,
                  children: [
                    OutlinedButton(
                      key: const Key('reviewDiscardButton'),
                      onPressed: saving ? null : _confirmDiscard,
                      child: const Text('Discard'),
                    ),
                    FilledButton(
                      key: const Key('reviewSaveButton'),
                      onPressed: saving ? null : _save,
                      child: Text(saving ? 'Saving…' : 'Confirm & save task'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _taskChoices(bool saving) => _Banner(
    key: const Key('reviewMultipleTasks'),
    icon: Icons.warning_amber_outlined,
    text:
        'This announcement names several tasks, but one scan saves one task. '
        'Choose the one to save, then add its deadline.',
    child: _chips([
      for (final (index, choice) in _parsed.taskChoices.indexed)
        ChoiceChip(
          key: Key('reviewTaskChoice$index'),
          label: Text(choice.title),
          selected: _title.text == choice.title,
          onSelected: saving
              ? null
              : (_) => setState(() {
                  _title.text = choice.title;
                  _type = choice.type;
                }),
        ),
    ]),
  );

  Widget _titleField(bool saving, Map<String, String> errors) => _Field(
    key: _errorKeys['title'],
    label: 'Task title',
    status: _status(
      _parsed.title,
      _title.text.trim().isEmpty ? null : _title.text,
    ),
    control: true,
    child: TextField(
      key: const Key('reviewTitleField'),
      controller: _title,
      enabled: !saving,
      maxLines: null,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        errorText: errors['title'],
        errorMaxLines: 3,
        errorStyle: _errorStyle(context),
      ),
    ),
  );

  Widget _courseField(bool saving, Map<String, String> errors) {
    final candidates = [
      for (final course in widget.courses)
        if (_parsed.courseId.candidates.contains(course.id))
          _courseLabel(course),
    ];
    final unknownCode = _parsed.unknownCourseCode;
    return _Field(
      key: _errorKeys['courseId'],
      label: 'Course',
      status: _status(_parsed.courseId, _activeCourseId),
      hint: widget.courses.isEmpty
          ? 'You have no active courses. Add one in the Courses tab, then scan '
                'again.'
          : _activeCourseId != null
          ? null
          : candidates.length > 1
          ? 'The text matches several courses: ${candidates.join(', ')}.'
          : candidates.length == 1
          ? 'The text may mean ${candidates.single}. Choose the course.'
          : unknownCode != null
          ? '$unknownCode is not one of your courses. Choose a course.'
          : 'No matching course found. Choose one.',
      control: true,
      child: DropdownButtonFormField<String>(
        key: const Key('reviewCourseField'),
        isExpanded: true,
        initialValue: _activeCourseId,
        decoration: InputDecoration(
          errorText: errors['courseId'],
          errorMaxLines: 3,
          errorStyle: _errorStyle(context),
        ),
        items: [
          for (final course in widget.courses)
            DropdownMenuItem(
              value: course.id,
              child: Text(
                _courseLabel(course),
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: saving ? null : (value) => setState(() => _courseId = value),
      ),
    );
  }

  static String _courseLabel(Course course) =>
      course.code == null ? course.name : '${course.code} · ${course.name}';

  Widget _typeField(bool saving, Map<String, String> errors) => _Field(
    key: _errorKeys['type'],
    label: 'Task type',
    status: _status(_parsed.type, _type),
    error: errors['type'],
    child: _chips([
      for (final type in AcademicTaskType.values)
        ChoiceChip(
          key: Key('reviewType_${type.name}'),
          label: Text(taskTypeLabel(type)),
          selected: _type == type,
          onSelected: saving ? null : (_) => setState(() => _type = type),
        ),
    ]),
  );

  Widget _deadlineField(
    bool saving,
    Map<String, String> allErrors,
    Map<String, String> errors,
  ) {
    final localizations = MaterialLocalizations.of(context);
    final date = _date;
    final minutes = _minuteOfDay;
    final isComplete = date != null && minutes != null;
    return _Field(
      key: _errorKeys['deadline'],
      label: 'Deadline',
      hint: [
        ?_issueHint(_parsed.date, _date, _dateHints),
        ?_issueHint(_parsed.minuteOfDay, _minuteOfDay, _timeHints),
        if (isComplete && !allErrors.containsKey('deadline') && _hasPassed)
          'This deadline has already passed.',
        'Time zone: ${widget.timeZoneId}',
      ].join('\n'),
      // A clock-change problem is shown at once: the text itself has it.
      error: isComplete ? allErrors['deadline'] : errors['deadline'],
      child: Wrap(
        spacing: StudyFlowSpacing.lg,
        runSpacing: StudyFlowSpacing.md,
        children: [
          _picker(
            label: 'Date',
            buttonKey: const Key('reviewDateButton'),
            icon: Icons.calendar_today_outlined,
            value: date == null
                ? 'Choose date'
                : localizations.formatShortDate(date),
            status: _status(_parsed.date, date, _dateIsDetected),
            onPressed: saving ? null : _pickDate,
          ),
          _picker(
            label: 'Time',
            buttonKey: const Key('reviewTimeButton'),
            icon: Icons.schedule,
            value: minutes == null
                ? 'Choose time'
                : localizations.formatTimeOfDay(
                    TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
                  ),
            status: _status(_parsed.minuteOfDay, minutes),
            onPressed: saving ? null : _pickTime,
          ),
        ],
      ),
    );
  }

  static const _dateHints = {
    FieldIssue.missing: 'No deadline date found. Enter it if you know it.',
    FieldIssue.ambiguous:
        'The date is unclear, for example its year or its day and month order. '
        'Check the announcement.',
    FieldIssue.invalid: 'The announcement has a date that does not exist. Choose the right one.',
  };
  static const _timeHints = {
    FieldIssue.missing: 'No time in the announcement. Add the deadline time.',
    FieldIssue.ambiguous:
        'The time is unclear, for example morning or evening. Check the '
        'announcement.',
    FieldIssue.invalid: 'The announcement has a time that does not exist. Choose the right one.',
  };

  static String? _issueHint(
    ParsedField<Object> parsed,
    Object? current,
    Map<FieldIssue, String> hints,
  ) => current == null ? hints[parsed.issue] : null;

  bool get _dateIsDetected {
    final parsed = _parsed.date.value;
    final date = _date;
    return parsed != null &&
        date != null &&
        parsed.year == date.year &&
        parsed.month == date.month &&
        parsed.day == date.day;
  }

  /// Only called for a deadline that exists once in the profile time zone.
  bool get _hasPassed => TimeZoneConverter.localToUtc(
    timeZoneId: widget.timeZoneId,
    year: _date!.year,
    month: _date!.month,
    day: _date!.day,
    hour: _minuteOfDay! ~/ 60,
    minute: _minuteOfDay! % 60,
  ).isBefore(ref.read(taskClockProvider).now().toUtc());

  Widget _picker({
    required String label,
    required Key buttonKey,
    required IconData icon,
    required String value,
    required _FieldStatus status,
    required VoidCallback? onPressed,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: StudyFlowSpacing.xs,
    children: [
      _FieldHeader(label: label, status: status),
      OutlinedButton.icon(
        key: buttonKey,
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(value),
      ),
    ],
  );

  Widget _descriptionField(bool saving) => _Field(
    label: 'Description (optional)',
    status: _status(
      _parsed.description,
      _description.text.trim().isEmpty ? null : _description.text,
    ),
    control: true,
    child: TextField(
      key: const Key('reviewDescriptionField'),
      controller: _description,
      enabled: !saving,
      minLines: 3,
      maxLines: 8,
      decoration: const InputDecoration(),
    ),
  );

  Widget _estimateField(bool saving, Map<String, String> errors) => _Field(
    key: _errorKeys['estimatedMinutes'],
    label: 'Estimated duration (minutes)',
    status: _estimate.text.trim().isEmpty
        ? _FieldStatus.youProvide
        : _FieldStatus.added,
    hint: 'Only you can estimate this.',
    control: true,
    child: TextField(
      key: const Key('reviewEstimateField'),
      controller: _estimate,
      enabled: !saving,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        errorText: errors['estimatedMinutes'],
        errorMaxLines: 3,
        errorStyle: _errorStyle(context),
      ),
    ),
  );

  Widget _priorityField(bool saving, Map<String, String> errors) => _Field(
    key: _errorKeys['priority'],
    label: 'Priority',
    status: _priority == null ? _FieldStatus.youProvide : _FieldStatus.added,
    hint: 'Your call. Never inferred from the text.',
    error: errors['priority'],
    child: _chips([
      for (final priority in AcademicTaskPriority.values)
        ChoiceChip(
          key: Key('reviewPriority_${priority.name}'),
          label: Text(taskPriorityLabel(priority)),
          selected: _priority == priority,
          onSelected: saving
              ? null
              : (_) => setState(() => _priority = priority),
        ),
    ]),
  );

  Widget _recognizedText(TextTheme textTheme) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      key: const Key('reviewRecognizedText'),
      title: const Text('Recognized text'),
      subtitle: const Text('Compare it with the fields. It is not saved.'),
      shape: const Border(),
      childrenPadding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
      expandedAlignment: AlignmentDirectional.centerStart,
      children: [
        SelectableText(widget.recognizedText, style: textTheme.bodyMedium),
      ],
    ),
  );

  Widget _reviewedField(bool saving, Map<String, String> errors) => Column(
    key: _errorKeys['reviewed'],
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: CheckboxListTile(
          key: const Key('reviewConfirmedCheckbox'),
          value: _reviewed,
          onChanged: saving
              ? null
              : (value) => setState(() => _reviewed = value ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text("I've reviewed these details"),
          subtitle: const Text('Required before saving'),
        ),
      ),
      if (errors['reviewed'] case final error?) _ErrorText(error),
    ],
  );

  static Widget _chips(List<Widget> chips) => Wrap(
    spacing: StudyFlowSpacing.sm,
    runSpacing: StudyFlowSpacing.xs,
    children: chips,
  );

  static _FieldStatus _status<T extends Object>(
    ParsedField<T> parsed,
    Object? current, [
    bool? isDetected,
  ]) {
    if (current != null) {
      return isDetected ?? current == parsed.value
          ? _FieldStatus.detected
          : _FieldStatus.added;
    }
    return switch (parsed.issue) {
      FieldIssue.ambiguous => _FieldStatus.unclear,
      FieldIssue.invalid => _FieldStatus.invalid,
      FieldIssue.missing || null => _FieldStatus.notFound,
    };
  }

  Future<void> _pickDate() async {
    final now = ref.read(taskClockProvider).now();
    DateTime today;
    try {
      today = TimeZoneConverter.utcToLocal(now, widget.timeZoneId);
    } on InvalidTimeZoneException {
      return; // The form already asks to fix the profile time zone.
    }
    final first = DateTime(today.year - 5);
    final last = DateTime(today.year + 20);
    var initial = _date ?? DateTime(today.year, today.month, today.day);
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final value = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (value != null && mounted) setState(() => _date = value);
  }

  Future<void> _pickTime() async {
    final minutes = _minuteOfDay ?? 17 * 60;
    final value = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (value != null && mounted) {
      setState(() => _minuteOfDay = value.hour * 60 + value.minute);
    }
  }

  Future<void> _save() async {
    final errors = _errors;
    if (errors.isNotEmpty) {
      setState(() => _submitted = true);
      final first = _fieldOrder.firstWhere(errors.containsKey);
      final target = _errorKeys[first]!.currentContext;
      if (target != null) {
        await Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 250),
        );
      }
      return;
    }
    FocusScope.of(context).unfocus();
    final saved = await ref
        .read(taskReviewControllerProvider.notifier)
        .save(_input);
    if (saved && mounted) Navigator.of(context).pop(true);
  }

  String _saveMessage(TaskRepositoryFailure failure) =>
      TaskReviewController.isUnconfirmed(failure)
      ? 'We could not confirm that the task was saved. Check your connection '
            'and try again. Trying again will not create a second task.'
      : taskErrorMessage(failure);

  Future<void> _confirmDiscard() async {
    final mayBeSaved = ref
        .read(taskReviewControllerProvider.notifier)
        .mayBeSaved;
    final discard = await showConfirmDialog(
      context,
      title: 'Discard this scan?',
      message: mayBeSaved
          ? 'The last save could not be confirmed, so this task may already be '
                'in Tasks. Check there before scanning it again.'
          : 'The extracted details will be lost. Nothing has been saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      destructive: true,
    );
    if (discard && mounted) Navigator.of(context).pop(false);
  }
}

/// Where a field's current value comes from.
enum _FieldStatus {
  detected('Detected'),
  added('Added by you'),
  youProvide('You provide'),
  notFound('Not found'),
  unclear('Unclear'),
  invalid('Invalid');

  const _FieldStatus(this.label);

  final String label;

  bool get isDone => this == detected || this == added;
}

class _FieldHeader extends StatelessWidget {
  const _FieldHeader({required this.label, required this.status});

  final String label;
  final _FieldStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = context.studyFlowColors;
    final textTheme = Theme.of(context).textTheme;
    return Wrap(
      spacing: StudyFlowSpacing.sm,
      runSpacing: StudyFlowSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(label, style: textTheme.titleMedium),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: StudyFlowSpacing.sm,
            vertical: StudyFlowSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: status.isDone ? colors.successTint : colors.warningTint,
            borderRadius: BorderRadius.circular(StudyFlowRadius.small),
          ),
          child: Text(
            status.label,
            style: textTheme.labelMedium?.copyWith(
              color: status.isDone
                  ? colors.onSuccessTint
                  : colors.onWarningTint,
            ),
          ),
        ),
      ],
    );
  }
}

/// Label and status, the control, a hint and an error.
class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.label,
    this.status,
    this.hint,
    this.error,
    this.control = false,
    required this.child,
  });

  final String label;

  /// [child] is a single input without a label of its own.
  final bool control;

  /// `null` when the parts of the field have their own status.
  final _FieldStatus? status;
  final String? hint;
  final String? error;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final status = this.status;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (status == null)
          Text(label, style: textTheme.titleMedium)
        else
          _FieldHeader(label: label, status: status),
        const SizedBox(height: StudyFlowSpacing.sm),
        // One node: screen readers hear the label on the control itself.
        if (control)
          MergeSemantics(
            child: Semantics(label: label, child: child),
          )
        else
          child,
        if (hint case final hint?) ...[
          const SizedBox(height: StudyFlowSpacing.xs),
          Text(hint, style: textTheme.bodySmall),
        ],
        if (error case final error?) _ErrorText(error),
      ],
    );
  }
}

/// `colorScheme.error` is too light for small text (D-011).
TextStyle? _errorStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: context.studyFlowColors.onUrgentTint);

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: StudyFlowSpacing.xs),
    child: Semantics(
      liveRegion: true,
      child: Text(message, style: _errorStyle(context)),
    ),
  );
}

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.icon,
    required this.text,
    this.urgent = false,
    this.child,
  });

  final IconData icon;
  final String text;
  final bool urgent;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final colors = context.studyFlowColors;
    final foreground = urgent ? colors.onUrgentTint : colors.onWarningTint;
    final isNotice = urgent || child != null;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      liveRegion: urgent,
      child: Container(
        padding: const EdgeInsets.all(StudyFlowSpacing.md),
        decoration: BoxDecoration(
          color: urgent
              ? colors.urgentTint
              : isNotice
              ? colors.warningTint
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: StudyFlowSpacing.sm,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: StudyFlowSpacing.sm,
              children: [
                Icon(icon, color: isNotice ? foreground : scheme.primary),
                Expanded(
                  child: Text(
                    text,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: isNotice ? foreground : scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            ?child,
          ],
        ),
      ),
    );
  }
}
