import 'package:material_ui/material_ui.dart';

import '../core/theme/studyflow_tokens.dart';
import '../core/widgets/widgets.dart';
import '../features/profile/presentation/widgets/profile_button.dart';

/// Temporary root screen for a tab whose feature is not implemented yet.
///
/// States plainly that nothing is implemented and which task delivers the
/// real screen, so the shell never claims features that do not exist.
class PlaceholderTabScreen extends StatelessWidget {
  const PlaceholderTabScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.deliveredBy,
  });

  final String title;
  final IconData icon;

  /// Task that replaces this placeholder, e.g. `SF-011 (courses)`.
  final String deliveredBy;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Profile (S24, SF-010) hosts log out.
      appBar: AppBar(title: Text(title), actions: const [ProfileButton()]),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(
              StudyFlowSpacing.screenPadding,
              StudyFlowSpacing.sm,
              StudyFlowSpacing.screenPadding,
              0,
            ),
            child: PlaceholderBadge(),
          ),
          Expanded(
            child: EmptyStateView(
              icon: icon,
              title: '$title is not implemented yet',
              message:
                  'This tab is a placeholder. The real screen arrives '
                  'with $deliveredBy.',
            ),
          ),
        ],
      ),
    );
  }
}
