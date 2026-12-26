import 'package:material_ui/material_ui.dart';

import '../theme/studyflow_tokens.dart';

/// A labelled row of duration chips with one selected. Each chip has the key
/// `<keyPrefix>-<minutes>`. Used by first-time setup (S04) and Settings (S25).
class MinuteChoiceGroup extends StatelessWidget {
  const MinuteChoiceGroup({
    super.key,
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
