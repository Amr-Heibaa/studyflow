import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../profile/presentation/widgets/profile_button.dart';
import 'study_availability_screen.dart';
import 'timetable_screen.dart';

/// Calendar tab root until SF-016 delivers the calendar (S13).
///
/// Still a placeholder, but it opens the weekly timetable (SF-014) and Study
/// availability (S15, SF-015) so the student can set them up before the
/// calendar views exist.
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
            child: ListView(
              padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
              children: [
                Text(
                  'Calendar is not implemented yet',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: StudyFlowSpacing.sm),
                Text(
                  'The calendar arrives with SF-016. You can already set up '
                  'your weekly classes and when you are free to study.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: StudyFlowSpacing.lg),
                Card(
                  child: ListTile(
                    key: const Key('openTimetable'),
                    leading: const Icon(Icons.event_note_outlined),
                    title: const Text('Timetable'),
                    subtitle: const Text('Lectures, tutorials and labs'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const TimetableScreen(),
                      ),
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    key: const Key('openAvailability'),
                    leading: const Icon(Icons.schedule_outlined),
                    title: const Text('Study availability'),
                    subtitle: const Text('When you can study each week'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const StudyAvailabilityScreen(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
