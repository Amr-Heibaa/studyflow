import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/calendar_enums.dart';
import '../../../models/user_settings.dart';
import '../../auth/providers/auth_providers.dart';
import '../../settings/providers/settings_providers.dart';

typedef PreferencesChange = NotificationPreferences Function(
  NotificationPreferences current,
);

/// The last change made on S26.
@immutable
final class PreferencesEdit {
  const PreferencesEdit({
    this.change,
    this.saving = false,
    this.failed = false,
  });

  /// Not yet reported by the settings stream; applied to what is shown.
  final PreferencesChange? change;
  final bool saving;
  final bool failed;
}

/// Saves reminder switches and lead times (S26, SF-029) in `settings/main`.
final notificationPreferencesControllerProvider =
    NotifierProvider.autoDispose<
      NotificationPreferencesController,
      PreferencesEdit
    >(NotificationPreferencesController.new);

class NotificationPreferencesController extends Notifier<PreferencesEdit> {
  /// The settings when the last save started: the stream may repeat them.
  UserSettings? _before;

  /// Whether the stream reported the change while it was being saved.
  var _reported = false;

  @override
  PreferencesEdit build() {
    ref.watch(currentUidProvider);
    // Any newer settings replace the change shown here, also when another
    // device has undone it meanwhile.
    ref.listen(userSettingsProvider, (_, settings) {
      final change = state.change;
      if (change == null || settings is! AsyncData<UserSettings>) return;
      final stored = settings.value.notifications;
      if (state.saving) {
        if (change(stored) == stored) _reported = true;
      } else if (settings.value != _before) {
        state = const PreferencesEdit();
      }
    });
    return const PreferencesEdit();
  }

  Future<bool> setEnabled(NotificationType type, {required bool enabled}) =>
      _save((current) => current.withType(type, enabled: enabled));

  /// One lead time for deadlines and exams.
  Future<bool> setLeadMinutes(int minutes) =>
      _save((current) => current.withLeadMinutes(minutes));

  /// Changes only what the student touched, on the latest stored settings
  /// (D-046). Reminder settings do not raise the planning revision (D-029 f).
  Future<bool> _save(PreferencesChange change) async {
    if (state.saving) return false;
    final ref = this.ref; // Unmounted once the account changes.
    _before = ref.read(userSettingsProvider).value;
    _reported = false;
    state = PreferencesEdit(change: change, saving: true);
    // Leaving the screen does not lose the result of the save.
    final link = ref.keepAlive();
    try {
      await ref
          .read(settingsRepositoryProvider)
          .editSettings(
            (current) =>
                current.copyWith(notifications: change(current.notifications)),
          );
      if (ref.mounted) {
        state = PreferencesEdit(change: _reported ? null : change);
      }
      return true;
    } catch (_) {
      if (ref.mounted) state = const PreferencesEdit(failed: true);
      return false;
    } finally {
      link.close();
    }
  }
}
