import 'package:material_ui/material_ui.dart';

import '../core/theme/studyflow_tokens.dart';
import '../core/widgets/widgets.dart';
import '../features/auth/presentation/widgets/auth_widgets.dart';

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
      // Log out lives here until Profile/Settings (SF-010, SF-023) host it.
      appBar: AppBar(title: Text(title), actions: const [SignOutButton()]),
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
