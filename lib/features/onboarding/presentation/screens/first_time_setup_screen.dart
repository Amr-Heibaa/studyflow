import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/utils/document_id.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/minute_range.dart';
import '../../../../models/study_availability.dart';
import '../../../../models/user_settings.dart';
import '../../../calendar/presentation/widgets/time_range_editor.dart';
import '../../../calendar/providers/availability_providers.dart';
import '../../../courses/providers/course_providers.dart';
import '../../../profile/domain/profile_validators.dart';
import '../../../profile/providers/profile_providers.dart';
import '../../../settings/providers/settings_providers.dart';
import '../../domain/setup_defaults.dart';
import '../../providers/onboarding_providers.dart';

const _steps = [
  (
    title: 'Tell us about you',
    subtitle: 'This personalises your dashboard. University is optional.',
  ),
  (
    title: 'Add your courses',
    subtitle:
        'Add the courses you are taking this semester. You can add details '
        'later.',
  ),
  (
    title: 'When can you study?',
    subtitle:
        'Turn on the days you usually have free time. Adjust exact times '
        'later.',
  ),
  (
    title: 'Study preferences',
    subtitle: 'How long you like to focus, rest, and your daily maximum.',
  ),
];

/// S04 — First-time setup (SF-010): about you, courses, weekly availability
/// and study preferences. Every step is optional: "Continue" saves the step,
/// "Skip setup" leaves at once. Finishing or skipping sets
/// `onboardingCompleted`, so a returning student goes straight to the tabs.
class FirstTimeSetupScreen extends ConsumerStatefulWidget {
  const FirstTimeSetupScreen({super.key});

  @override
  ConsumerState<FirstTimeSetupScreen> createState() =>
      _FirstTimeSetupScreenState();
}

class _FirstTimeSetupScreenState extends ConsumerState<FirstTimeSetupScreen> {
  var _step = 0;
  String? _error;

  // Step 1.
  final _aboutForm = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _university = TextEditingController();
  var _aboutLoaded = false;

  // Step 2.
  final _courseForm = GlobalKey<FormState>();
  final _courseName = TextEditingController();
  final _courseCode = TextEditingController();
  final _drafts = <SetupCourseDraft>[];
  final _savedDrafts = <SetupCourseDraft>[];

  // Step 3.
  Map<int, List<MinuteRange>>? _days;
  StudyAvailability? _storedWeekly;

  // Step 4.
  int? _session;
  int? _break;
  int? _limit;

  @override
  void dispose() {
    _name.dispose();
    _university.dispose();
    _courseName.dispose();
    _courseCode.dispose();
    super.dispose();
  }

  bool get _saving => ref.watch(onboardingControllerProvider).isLoading;

  OnboardingController get _controller =>
      ref.read(onboardingControllerProvider.notifier);

  void _goTo(int step) => setState(() {
    _step = step;
    _error = null;
  });

  Future<void> _next() async {
    final saved = switch (_step) {
      0 => await _saveAbout(),
      1 => await _saveCourses(),
      2 => await _saveWeekly(),
      _ => await _finish(),
    };
    if (!mounted) return;
    if (!saved) {
      setState(() => _error ??= setupErrorMessage);
      return;
    }
    if (_step < _steps.length - 1) _goTo(_step + 1);
  }

  Future<bool> _saveAbout() async {
    if (!_aboutLoaded) return false;
    if (!(_aboutForm.currentState?.validate() ?? false)) {
      setState(() => _error = 'Check the highlighted fields.');
      return false;
    }
    return _controller.saveAbout(
      fullName: _name.text,
      university: _university.text,
    );
  }

  Future<bool> _saveCourses() async {
    if (_drafts.isEmpty) return true;
    return _controller.addCourses(
      List.of(_drafts),
      onSaved: (id) {
        if (!mounted) return;
        setState(() {
          final draft = _drafts.firstWhere((d) => d.id == id);
          _drafts.remove(draft);
          _savedDrafts.add(draft);
        });
      },
    );
  }

  Future<bool> _saveWeekly() async {
    final days = _days;
    final stored = _storedWeekly;
    if (days == null || stored == null) return false;
    return _controller.saveWeekly(stored.copyWith(days: days));
  }

  Future<bool> _finish() async {
    final session = _session;
    final pause = _break;
    final limit = _limit;
    if (session == null || pause == null || limit == null) return false;
    final saved = await _controller.savePreferences(
      sessionMinutes: session,
      breakMinutes: pause,
      dailyLimitMinutes: limit,
    );
    if (!saved || !mounted) return false;
    return _leave('Setup saved. Next: add your timetable and tasks.');
  }

  Future<void> _skip() async {
    final left = await _leave(
      'Setup skipped. You can add courses, availability and preferences '
      'any time.',
    );
    if (!left && mounted) setState(() => _error = setupErrorMessage);
  }

  /// Marks setup done; the gate then replaces this screen with the tabs.
  Future<bool> _leave(String message) async {
    final messenger = ScaffoldMessenger.of(context);
    final done = await _controller.complete();
    if (done) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
    return done;
  }

  void _addDraft() {
    if (!(_courseForm.currentState?.validate() ?? false)) return;
    final existing = ref.read(activeCoursesProvider).value ?? const [];
    setState(() {
      _drafts.add(
        SetupCourseDraft(
          id: newDocumentId(),
          name: _courseName.text.trim(),
          code: SetupCourseRules.normalizeCode(_courseCode.text),
          color:
              setupCourseColors[(existing.length +
                      _savedDrafts.length +
                      _drafts.length) %
                  setupCourseColors.length],
        ),
      );
      _courseName.clear();
      _courseCode.clear();
      _error = null;
    });
  }

  Iterable<String> get _takenCodes => [
    for (final course in ref.read(activeCoursesProvider).value ?? [])
      if (course.code != null) SetupCourseRules.normalizeCode(course.code!),
    for (final draft in [..._savedDrafts, ..._drafts]) draft.code,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final step = _steps[_step];
    final last = _step == _steps.length - 1;
    final saving = _saving;

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !saving) _goTo(_step - 1);
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: StudyFlowSpacing.screenPadding,
          title: Semantics(
            label: 'Step ${_step + 1} of ${_steps.length}',
            child: Row(
              children: [
                for (var i = 0; i < _steps.length; i++) ...[
                  if (i > 0) const SizedBox(width: StudyFlowSpacing.xs + 2),
                  Expanded(
                    child: Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: i <= _step
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              key: const Key('skipSetup'),
              onPressed: saving ? null : _skip,
              child: const Text('Skip setup'),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    StudyFlowSpacing.screenPadding + 4,
                    StudyFlowSpacing.sm,
                    StudyFlowSpacing.screenPadding + 4,
                    StudyFlowSpacing.xl,
                  ),
                  children: [
                    Text(
                      'Step ${_step + 1} of ${_steps.length}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: StudyFlowSpacing.xs),
                    Text(step.title, style: theme.textTheme.headlineSmall),
                    const SizedBox(height: StudyFlowSpacing.xs),
                    Text(
                      step.subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: StudyFlowSpacing.xl),
                    switch (_step) {
                      0 => _aboutStep(),
                      1 => _coursesStep(theme),
                      2 => _availabilityStep(theme),
                      _ => _preferencesStep(theme),
                    },
                    if (_error case final error?) ...[
                      const SizedBox(height: StudyFlowSpacing.lg),
                      Text(
                        error,
                        key: const Key('setupError'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
                child: Row(
                  children: [
                    if (_step > 0) ...[
                      OutlinedButton(
                        key: const Key('setupBack'),
                        onPressed: saving ? null : () => _goTo(_step - 1),
                        child: const Text('Back'),
                      ),
                      const SizedBox(width: StudyFlowSpacing.md),
                    ],
                    Expanded(
                      child: FilledButton(
                        key: const Key('setupNext'),
                        onPressed: saving ? null : _next,
                        child: saving
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(last ? 'Finish setup' : 'Continue'),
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

  // ---------------------------------------------------------------- step 1

  Widget _aboutStep() {
    final profile = ref.watch(studentProfileProvider);
    if (!_aboutLoaded && profile.value != null) {
      _name.text = profile.value!.fullName;
      _university.text = profile.value!.university ?? '';
      _aboutLoaded = true;
    }
    if (!_aboutLoaded) {
      return profile.hasError
          ? ErrorView(
              title: 'Could not load your profile',
              message: profileErrorMessage,
              onRetry: () => ref.invalidate(studentProfileProvider),
            )
          : const LoadingView();
    }
    return Form(
      key: _aboutForm,
      child: Column(
        children: [
          TextFormField(
            key: const Key('setupName'),
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Full name',
              hintText: 'Your name',
            ),
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            validator: ProfileValidators.fullName,
          ),
          const SizedBox(height: StudyFlowSpacing.lg),
          TextFormField(
            key: const Key('setupUniversity'),
            controller: _university,
            decoration: const InputDecoration(
              labelText: 'University (optional)',
              hintText: 'e.g. Riverside University',
            ),
            textCapitalization: TextCapitalization.words,
            validator: ProfileValidators.university,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- step 2

  Widget _coursesStep(ThemeData theme) {
    final existing = ref.watch(activeCoursesProvider).value ?? const [];
    final rows = [
      for (final course in existing)
        (name: course.name, code: course.code ?? '', color: course.color),
      for (final draft in _savedDrafts)
        if (!existing.any((c) => c.id == draft.id))
          (name: draft.name, code: draft.code, color: draft.color),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
            child: Form(
              key: _courseForm,
              child: Column(
                children: [
                  TextFormField(
                    key: const Key('setupCourseName'),
                    controller: _courseName,
                    decoration: const InputDecoration(
                      labelText: 'Course name',
                      hintText: 'e.g. Mobile Programming',
                    ),
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    validator: SetupCourseRules.name,
                  ),
                  const SizedBox(height: StudyFlowSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const Key('setupCourseCode'),
                          controller: _courseCode,
                          decoration: const InputDecoration(
                            labelText: 'Course code',
                            hintText: 'CSC422',
                          ),
                          textCapitalization: TextCapitalization.characters,
                          validator: (value) =>
                              SetupCourseRules.code(value, _takenCodes),
                          onFieldSubmitted: (_) => _addDraft(),
                        ),
                      ),
                      const SizedBox(width: StudyFlowSpacing.sm),
                      Padding(
                        padding: const EdgeInsets.only(
                          top: StudyFlowSpacing.xs,
                        ),
                        child: FilledButton.tonalIcon(
                          key: const Key('setupAddCourse'),
                          onPressed: _saving ? null : _addDraft,
                          icon: const Icon(Icons.add),
                          label: const Text('Add'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        for (final row in rows)
          _CourseRow(
            key: Key('savedCourse-${row.code}'),
            name: row.name,
            code: row.code,
            color: row.color,
            trailing: Text(
              'Saved',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        for (final draft in _drafts)
          _CourseRow(
            key: Key('draftCourse-${draft.code}'),
            name: draft.name,
            code: draft.code,
            color: draft.color,
            trailing: IconButton(
              key: Key('removeCourse-${draft.code}'),
              tooltip: 'Remove ${draft.code}',
              icon: const Icon(Icons.close),
              onPressed: _saving
                  ? null
                  : () => setState(() => _drafts.remove(draft)),
            ),
          ),
        if (rows.isEmpty && _drafts.isEmpty)
          Text(
            'No courses yet. Add at least one now, or skip and add them later '
            'from the Courses tab.',
            key: const Key('noSetupCourses'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------- step 3

  Widget _availabilityStep(ThemeData theme) {
    final weekly = ref.watch(weeklyAvailabilityProvider);
    if (_days == null && weekly.value != null) {
      _storedWeekly = weekly.value;
      _days = {
        for (var day = DateTime.monday; day <= DateTime.sunday; day++)
          day: weekly.value!.slotsFor(day),
      };
    }
    final days = _days;
    if (days == null) {
      return weekly.hasError
          ? ErrorView(
              title: 'Could not load your availability',
              message: availabilityErrorMessage,
              onRetry: () => ref.invalidate(weeklyAvailabilityProvider),
            )
          : const LoadingView();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Column(
            children: [
              for (var day = DateTime.monday; day <= DateTime.sunday; day++)
                SwitchListTile(
                  key: Key('setupDay-$day'),
                  title: Text(isoWeekdayNames[day]!),
                  subtitle: Text(
                    days[day]!.isEmpty
                        ? 'Not available'
                        : days[day]!.join(', '),
                  ),
                  value: days[day]!.isNotEmpty,
                  onChanged: _saving
                      ? null
                      : (on) => setState(() {
                          final stored = _storedWeekly!.slotsFor(day);
                          days[day] = !on
                              ? const []
                              : stored.isNotEmpty
                              ? stored
                              : [SetupDefaults.studySlotFor(day)];
                        }),
                ),
            ],
          ),
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        Text(
          'Total: ${formatStudyMinutes(days.values.fold(0, (sum, slots) => sum + totalMinutes(slots)))} per week. '
          'Fine-tune exact times later in Calendar → Study availability.',
          key: const Key('setupWeeklyTotal'),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- step 4

  Widget _preferencesStep(ThemeData theme) {
    final settings = ref.watch(userSettingsProvider);
    if (_session == null && settings.value != null) {
      final UserSettings stored = settings.value!;
      _session = stored.sessionMinutes;
      _break = stored.breakMinutes;
      _limit = stored.dailyLimitMinutes;
    }
    if (_session == null) {
      return settings.hasError
          ? ErrorView(
              title: 'Could not load your preferences',
              message: setupErrorMessage,
              onRetry: () => ref.invalidate(userSettingsProvider),
            )
          : const LoadingView();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ChoiceGroup(
          label: 'Focus session length',
          keyPrefix: 'sessionChip',
          choices: SetupDefaults.choicesWith(
            SetupDefaults.sessionChoices,
            _session!,
          ),
          selected: _session!,
          format: (m) => '$m min',
          onSelected: _saving ? null : (m) => setState(() => _session = m),
        ),
        _ChoiceGroup(
          label: 'Break between sessions',
          keyPrefix: 'breakChip',
          choices: SetupDefaults.choicesWith(
            SetupDefaults.breakChoices,
            _break!,
          ),
          selected: _break!,
          format: (m) => '$m min',
          onSelected: _saving ? null : (m) => setState(() => _break = m),
        ),
        _ChoiceGroup(
          label: 'Daily study limit',
          keyPrefix: 'limitChip',
          choices: SetupDefaults.choicesWith(
            SetupDefaults.dailyLimitChoices,
            _limit!,
          ),
          selected: _limit!,
          format: formatStudyMinutes,
          onSelected: _saving ? null : (m) => setState(() => _limit = m),
        ),
        Card(
          color: theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
                const SizedBox(width: StudyFlowSpacing.md),
                Expanded(
                  child: Text(
                    'The planner fits sessions into your free time, around '
                    'classes, without exceeding your daily limit.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CourseRow extends StatelessWidget {
  const _CourseRow({
    super.key,
    required this.name,
    required this.code,
    required this.color,
    required this.trailing,
  });

  final String name;
  final String code;
  final String color;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final swatch = Color(int.parse(color.substring(1), radix: 16) | 0xFF000000);
    return Card(
      margin: const EdgeInsets.only(bottom: StudyFlowSpacing.listGap),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: swatch,
          foregroundColor:
              ThemeData.estimateBrightnessForColor(swatch) == Brightness.dark
              ? StudyFlowPalette.cardLight
              : StudyFlowPalette.textPrimary,
          child: Text(ProfileValidators.initials(name)),
        ),
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: code.isEmpty ? null : Text(code),
        trailing: trailing,
      ),
    );
  }
}

class _ChoiceGroup extends StatelessWidget {
  const _ChoiceGroup({
    required this.label,
    required this.keyPrefix,
    required this.choices,
    required this.selected,
    required this.format,
    required this.onSelected,
  });

  final String label;
  final String keyPrefix;
  final List<int> choices;
  final int selected;
  final String Function(int minutes) format;
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: StudyFlowSpacing.sectionGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: StudyFlowSpacing.sm),
          Wrap(
            spacing: StudyFlowSpacing.sm,
            runSpacing: StudyFlowSpacing.sm,
            children: [
              for (final minutes in choices)
                ChoiceChip(
                  key: Key('$keyPrefix-$minutes'),
                  label: Text(format(minutes)),
                  selected: minutes == selected,
                  onSelected: onSelected == null
                      ? null
                      : (_) => onSelected!(minutes),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
