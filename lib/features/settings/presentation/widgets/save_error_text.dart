import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_colors.dart';
import '../../../../core/theme/studyflow_tokens.dart';

/// Tells the student that a change on S25 was not saved.
class SaveErrorText extends StatelessWidget {
  const SaveErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.studyFlowColors.urgentTint,
    child: Padding(
      padding: const EdgeInsets.all(StudyFlowSpacing.md),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: context.studyFlowColors.onUrgentTint),
        ),
      ),
    ),
  );
}
