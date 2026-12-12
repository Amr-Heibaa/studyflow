import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../profile/presentation/widgets/profile_button.dart';
import 'study_availability_screen.dart';

/// Calendar tab root until SF-016 delivers the calendar (S13).
///
/// Still a placeholder, but it opens Study availability (S15, SF-015) so the
/// student can set free time before the Planner, Settings and first-time
/// setup screens that will also link to it exist.
class CalendarTabScreen extends StatelessWidget {
  const CalendarTabScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: const [ProfileButton()],
      ),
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
              icon: Icons.calendar_month_outlined,
              title: 'Calendar is not implemented yet',
              message:
                  'The calendar arrives with SF-016 (calendar). You can '
                  'already set when you are free to study.',
              actionLabel: 'Study availability',
              onAction: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const StudyAvailabilityScreen(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
