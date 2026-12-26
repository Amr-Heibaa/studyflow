import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/calendar_enums.dart';
import '../../../../models/user_settings.dart';
import '../../../auth/presentation/widgets/log_out.dart';
import '../../../calendar/presentation/screens/study_availability_screen.dart';
import '../../../calendar/presentation/widgets/time_range_editor.dart'
    show formatStudyMinutes;
import '../../providers/settings_providers.dart';
import '../../providers/theme_providers.dart';
import '../widgets/save_error_text.dart';
import '../widgets/study_preferences_sheet.dart';

/// Notification Preferences (S26), opened from Settings.
///
/// **Seam until SF-029 (SFP-33):** null, so the entry is shown as
/// unavailable. That task returns its screen here, e.g.
/// `(ref) => (_) => const NotificationPreferencesScreen()`.
final notificationPreferencesScreenProvider = Provider<WidgetBuilder?>(
  (ref) => null,
);

/// S25 — Settings (SF-023): theme, study preferences, links to Study
/// availability (S15) and Notification Preferences (S26), and log out.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: switch (ref.watch(userSettingsProvider)) {
        AsyncValue(value: final UserSettings settings) => ListView(
          padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
          children: [
            const _SectionTitle('Appearance'),
            const _ThemeCard(),
            const _SectionTitle('Planning'),
            _PlanningCard(settings),
            const _SectionTitle('General'),
            const _NotificationsCard(),
          ],
        ),
        AsyncValue(hasError: true) => ErrorView(
          title: 'Could not load your settings',
          message: 'Check your connection and try again.',
          onRetry: () => ref.invalidate(userSettingsOf),
        ),
        _ => const LoadingView(label: 'Loading settings…'),
      },
      // Always reachable, whatever state the settings are in; down here a
      // snack bar appears above it instead of covering it.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
          child: OutlinedButton.icon(
            key: const Key('settingsLogout'),
            onPressed: () => confirmLogOut(context),
            icon: const Icon(Icons.logout),
            label: const Text('Log out'),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(
      top: StudyFlowSpacing.sm,
      bottom: StudyFlowSpacing.sm,
    ),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

class _ThemeCard extends ConsumerWidget {
  const _ThemeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final change = ref.watch(themeControllerProvider);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: RadioGroup<ThemePreference>(
        groupValue: ref.watch(selectedThemeProvider),
        onChanged: (theme) {
          if (theme != null) {
            ref.read(themeControllerProvider.notifier).select(theme);
          }
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (theme, icon, label) in const [
              (ThemePreference.light, Icons.light_mode_outlined, 'Light'),
              (ThemePreference.dark, Icons.dark_mode_outlined, 'Dark'),
              (
                ThemePreference.system,
                Icons.brightness_auto_outlined,
                'System default',
              ),
            ])
              RadioListTile<ThemePreference>(
                key: Key('theme-${theme.name}'),
                value: theme,
                controlAffinity: ListTileControlAffinity.trailing,
                secondary: Icon(icon),
                title: Text(label),
              ),
            if (change.saving)
              Padding(
                padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    'Saving…',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            if (change.failed)
              const SaveErrorText(
                'Could not save your theme. Check your connection and try '
                'again.',
              ),
          ],
        ),
      ),
    );
  }
}

class _PlanningCard extends StatelessWidget {
  const _PlanningCard(this.settings);

  final UserSettings settings;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        ListTile(
          key: const Key('studyPreferences'),
          leading: const Icon(Icons.tune),
          title: const Text('Study preferences'),
          subtitle: Text(
            '${settings.sessionMinutes} min sessions · '
            '${settings.breakMinutes} min breaks · '
            '${formatStudyMinutes(settings.dailyLimitMinutes)}/day',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showStudyPreferencesSheet(context, settings),
        ),
        ListTile(
          key: const Key('studyAvailability'),
          leading: const Icon(Icons.schedule),
          title: const Text('Study availability'),
          subtitle: const Text('Weekly study times and date changes'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const StudyAvailabilityScreen(),
            ),
          ),
        ),
      ],
    ),
  );
}

class _NotificationsCard extends ConsumerWidget {
  const _NotificationsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final screen = ref.watch(notificationPreferencesScreenProvider);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: const Key('notificationPreferences'),
        leading: const Icon(Icons.notifications_outlined),
        title: const Text('Notification preferences'),
        subtitle: Text(
          screen == null ? 'Not available yet' : 'Choose your reminders',
        ),
        trailing: screen == null ? null : const Icon(Icons.chevron_right),
        onTap: screen == null
            ? null
            : () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: screen)),
      ),
    );
  }
}
