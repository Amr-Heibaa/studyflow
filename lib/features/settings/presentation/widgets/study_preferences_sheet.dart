import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/user_settings.dart';
import '../../../calendar/presentation/widgets/time_range_editor.dart'
    show formatStudyMinutes;
import '../../../onboarding/domain/setup_defaults.dart';
import '../../providers/settings_providers.dart';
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
  // What the student picked here; null follows the stored value, which can
  // change while the sheet is open (another save or device).
  int? _session;
  int? _break;
  int? _limit;

  Future<void> _save() async {
    if (_session == null && _break == null && _limit == null) {
      Navigator.of(context).pop(); // Nothing to save, so claim nothing.
      return;
    }
    // The student may close the sheet before the save ends.
    final messenger = ScaffoldMessenger.of(context);
    final sheet = ModalRoute.of(context)!;
    final saved = await ref
        .read(studyPreferencesControllerProvider.notifier)
        // Only what the student picked, so a value edited on another device
        // is kept. Not compared with the shown value: that can be out of date,
        // and the repository compares with the stored one.
        .save(
          sessionMinutes: _session,
          breakMinutes: _break,
          dailyLimitMinutes: _limit,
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
    final stored = ref.watch(userSettingsProvider).value ?? widget.initial;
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
            _session ?? stored.sessionMinutes,
            (m) => '$m min',
            (m) => _session = m,
          ),
          group(
            'Break between sessions',
            'breakChip',
            SetupDefaults.breakChoices,
            _break ?? stored.breakMinutes,
            (m) => '$m min',
            (m) => _break = m,
          ),
          group(
            'Daily study limit',
            'limitChip',
            SetupDefaults.dailyLimitChoices,
            _limit ?? stored.dailyLimitMinutes,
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
