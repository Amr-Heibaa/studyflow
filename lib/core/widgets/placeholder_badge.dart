import 'package:material_ui/material_ui.dart';

import '../theme/studyflow_colors.dart';
import '../theme/studyflow_tokens.dart';

/// A small tag for demo or placeholder content.
class PlaceholderBadge extends StatelessWidget {
  const PlaceholderBadge({super.key, this.label = 'PLACEHOLDER'});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.studyFlowColors;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.warningTint,
          borderRadius: BorderRadius.circular(StudyFlowRadius.small),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: StudyFlowSpacing.sm,
            vertical: StudyFlowSpacing.xs,
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: colors.onWarningTint, letterSpacing: 0.8),
          ),
        ),
      ),
    );
  }
}
