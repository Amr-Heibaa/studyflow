import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/services/local_notifications.dart';
import '../../../../core/theme/studyflow_colors.dart';
import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/calendar_enums.dart';
import '../../../../models/user_settings.dart';
import '../../../settings/presentation/widgets/save_error_text.dart';
import '../../../settings/providers/settings_providers.dart';
import '../../domain/reminders.dart';
import '../../providers/notification_preferences_controller.dart';
import '../../providers/reminder_providers.dart';

/// S26 — Notification Preferences (SF-029, SF-030), opened from Settings (S25).
class NotificationPreferencesScreen extends ConsumerWidget {
  const NotificationPreferencesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: switch (ref.watch(userSettingsProvider)) {
        AsyncValue(value: final UserSettings settings) => _Preferences(
          settings.notifications,
        ),
        AsyncValue(hasError: true) => ErrorView(
          title: 'Could not load your settings',
          message: 'Check your connection and try again.',
          onRetry: () => ref.invalidate(userSettingsOf),
        ),
        _ => const LoadingView(label: 'Loading settings…'),
      },
    );
  }
}

class _Preferences extends ConsumerWidget {
  const _Preferences(this.stored);

  final NotificationPreferences stored;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final edit = ref.watch(notificationPreferencesControllerProvider);
    final controller = ref.read(
      notificationPreferencesControllerProvider.notifier,
    );
    final shown = edit.change?.call(stored) ?? stored;
    final hint = Theme.of(context).textTheme.bodySmall;
    final supported = ref.watch(remindersSupportedProvider).value ?? true;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (supported)
            const _PermissionCard()
          else
            const _WarningCard(
              key: Key('remindersUnsupported'),
              message:
                  'Reminders need Android 8 or later, so this phone will not '
                  'show any. Everything else works as usual.',
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: StudyFlowSpacing.sectionGap),
            child: Text(
              'Reminder times are approximate. Android can deliver a reminder '
              'late, even after a class or study session has started.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (type, title, subtitle) in const [
                  (
                    NotificationType.deadline,
                    'Assignment reminders',
                    'Before assignment and project deadlines',
                  ),
                  (
                    NotificationType.exam,
                    'Exam reminders',
                    'Before quizzes and exams',
                  ),
                  (
                    NotificationType.classReminder,
                    'Class reminders',
                    'About $classReminderMinutes minutes before each class',
                  ),
                  (
                    NotificationType.studySession,
                    'Study session reminders',
                    'About $sessionReminderMinutes minutes before a planned session',
                  ),
                  (
                    NotificationType.missedSession,
                    'Missed session and overdue task alerts',
                    'About $alertDelayMinutes minutes after a session ends '
                        'without a log or a task passes its deadline',
                  ),
                ])
                  SwitchListTile(
                    key: Key('notify-${type.name}'),
                    title: Text(title),
                    subtitle: Text(subtitle),
                    value: shown.isEnabled(type),
                    onChanged: edit.saving
                        ? null
                        : (on) => controller.setEnabled(type, enabled: on),
                  ),
              ],
            ),
          ),
          // Between the switches and the lead time, so it is seen from both.
          if (edit.saving)
            Semantics(liveRegion: true, child: Text('Saving…', style: hint)),
          if (edit.failed)
            const SaveErrorText(
              'Could not save your reminders. Check your connection and try '
              'again.',
            ),
          const SizedBox(height: StudyFlowSpacing.sectionGap),
          MinuteChoiceGroup(
            label: 'Deadline reminder lead time',
            keyPrefix: 'leadChip',
            choices: NotificationPreferences.leadMinutesChoices,
            selected: shown.leadMinutes(NotificationType.deadline),
            format: _leadLabel,
            onSelected: edit.saving ? null : controller.setLeadMinutes,
          ),
          const SizedBox(height: StudyFlowSpacing.sm),
          Text(
            'The lead time applies to assignment and exam reminders. A deadline '
            'closer than that gets no reminder. Quizzes and exams get no overdue '
            'alert.',
            style: hint,
          ),
        ],
      ),
    );
  }
}

String _leadLabel(int minutes) => switch (minutes) {
  60 => '1 hour',
  1440 => '1 day',
  10080 => '1 week',
  _ => '${minutes ~/ 1440} days',
};

/// Shown while Android blocks this app's notifications. The switches below
/// keep working: they apply as soon as notifications are allowed.
class _PermissionCard extends ConsumerStatefulWidget {
  const _PermissionCard();

  @override
  ConsumerState<_PermissionCard> createState() => _PermissionCardState();
}

class _PermissionCardState extends ConsumerState<_PermissionCard> {
  /// The student may allow notifications in the phone's settings meanwhile.
  late final _lifecycle = AppLifecycleListener(
    onResume: () => ref.invalidate(notificationsAllowedProvider),
  );

  /// Android refused, perhaps without asking: only its settings can help.
  bool _refused = false;

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _allow() async {
    final notifications = ref.read(localNotificationsProvider);
    try {
      if (_refused) {
        await notifications.openSettings();
        return;
      }
      final allowed = await notifications.requestPermission();
      if (!mounted) return;
      setState(() => _refused = !allowed);
    } catch (_) {
      // Another request is still open, or this phone has no such page.
      if (!mounted) return;
      setState(() => _refused = true);
    }
    ref.invalidate(notificationsAllowedProvider);
  }

  @override
  Widget build(BuildContext context) {
    // Unknown (loading or unreadable) shows nothing rather than a false alarm.
    if (ref.watch(notificationsAllowedProvider).value ?? true) {
      return const SizedBox.shrink();
    }
    return _WarningCard(
      key: const Key('notificationsBlocked'),
      message:
          'Notifications are off for StudyFlow, so you will not see any '
          'reminders. Everything else works as usual.',
      action: OutlinedButton(
        key: const Key('allowNotifications'),
        style: OutlinedButton.styleFrom(
          foregroundColor: context.studyFlowColors.onWarningTint,
        ),
        onPressed: _allow,
        child: Text(_refused ? 'Open phone settings' : 'Allow notifications'),
      ),
    );
  }
}

class _WarningCard extends StatelessWidget {
  const _WarningCard({super.key, required this.message, this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.studyFlowColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: StudyFlowSpacing.sectionGap),
      child: Card(
        color: colors.warningTint,
        child: Padding(
          padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: colors.onWarningTint),
              ),
              if (action case final action?) ...[
                const SizedBox(height: StudyFlowSpacing.sm),
                action,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
