import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/user_settings.dart';
import '../../../calendar/presentation/widgets/time_range_editor.dart'
    show formatStudyMinutes;
import '../../../onboarding/domain/setup_defaults.dart';
import '../../providers/study_preferences_controller.dart';
import 'save_error_text.dart';

const _failed =
    'Could not save your study preferences. Check your connection and try '
    'again.';

/// Edits session, break and daily-limit minutes on S25 (SF-023).
Future<void> showStudyPreferencesSheet(
  BuildContext context,
  UserSettings settings,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _StudyPreferencesSheet(settings),
  );
}

class _StudyPreferencesSheet extends ConsumerStatefulWidget {
  const _StudyPreferencesSheet(this.initial);

  final UserSettings initial;

  @override
  ConsumerState<_StudyPreferencesSheet> createState() =>
      _StudyPreferencesSheetState();
}

class _StudyPreferencesSheetState
    extends ConsumerState<_StudyPreferencesSheet> {
  late var _session = widget.initial.sessionMinutes;
  late var _break = widget.initial.breakMinutes;
  late var _limit = widget.initial.dailyLimitMinutes;

  Future<void> _save() async {
    // Only what the student changed, so a value edited on another device in
    // the meantime is kept.
    int? changed(int value, int before) => value == before ? null : value;
    final initial = widget.initial;
    // The student may close the sheet before the save ends.
    final messenger = ScaffoldMessenger.of(context);
    final sheet = ModalRoute.of(context)!;
    final saved = await ref
        .read(studyPreferencesControllerProvider.notifier)
        .save(
          sessionMinutes: changed(_session, initial.sessionMinutes),
          breakMinutes: changed(_break, initial.breakMinutes),
          dailyLimitMinutes: changed(_limit, initial.dailyLimitMinutes),
        );
    if (!messenger.mounted) return; // The session ended.
    final open = mounted && sheet.isCurrent;
    if (!saved && open) return; // The sheet shows the error.
    if (open) Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(saved ? 'Study preferences saved' : _failed)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final save = ref.watch(studyPreferencesControllerProvider);
    final saving = save.isLoading;
    Widget group(
      String label,
      String keyPrefix,
      List<int> choices,
      int selected,
      String Function(int) format,
      ValueChanged<int> onSelected,
    ) => MinuteChoiceGroup(
      label: label,
      keyPrefix: keyPrefix,
      choices: SetupDefaults.choicesWith(choices, selected),
      selected: selected,
      format: format,
      onSelected: saving ? null : (m) => setState(() => onSelected(m)),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        StudyFlowSpacing.screenPadding,
        0,
        StudyFlowSpacing.screenPadding,
        StudyFlowSpacing.screenPadding,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Study preferences',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: StudyFlowSpacing.lg),
          group(
            'Focus session length',
            'sessionChip',
            SetupDefaults.sessionChoices,
            _session,
            (m) => '$m min',
            (m) => _session = m,
          ),
          group(
            'Break between sessions',
            'breakChip',
            SetupDefaults.breakChoices,
            _break,
            (m) => '$m min',
            (m) => _break = m,
          ),
          group(
            'Daily study limit',
            'limitChip',
            SetupDefaults.dailyLimitChoices,
            _limit,
            formatStudyMinutes,
            (m) => _limit = m,
          ),
          if (save.hasError) ...[
            const SaveErrorText(_failed),
            const SizedBox(height: StudyFlowSpacing.lg),
          ],
          FilledButton(
            key: const Key('savePreferences'),
            onPressed: saving ? null : _save,
            child: Text(saving ? 'Saving…' : 'Save'),
          ),
        ],
      ),
    );
  }
}
