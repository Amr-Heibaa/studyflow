import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/calendar_enums.dart';
import '../../../models/user_settings.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/settings_repository.dart';
import 'settings_providers.dart';

/// The theme of the whole app (SF-023), read by `StudyFlowApp`.
///
/// Derived from the signed-in student's stored settings, so it can never be
/// another account's. [ThemeMode.system] while signed out, while settings
/// load, and when they cannot be read. Change it with
/// [themeControllerProvider].
final themeModeProvider = Provider<ThemeMode>(
  (ref) => switch (ref.watch(selectedThemeProvider)) {
    ThemePreference.light => ThemeMode.light,
    ThemePreference.dark => ThemeMode.dark,
    ThemePreference.system => ThemeMode.system,
  },
);

/// The choice the theme control shows: the one being saved, else the stored
/// one.
final selectedThemeProvider = Provider<ThemePreference>((ref) {
  final choice = ref.watch(themeControllerProvider.select((c) => c.choice));
  final stored = ref.watch(
    userSettingsProvider.select((settings) => settings.value?.theme),
  );
  return choice ?? stored ?? ThemePreference.system;
});

/// Progress of the last theme change.
@immutable
final class ThemeChange {
  const ThemeChange({this.choice, this.saving = false, this.failed = false});

  /// Shown instead of the stored theme until the settings stream reports the
  /// save; null when there is nothing to bridge.
  final ThemePreference? choice;
  final bool saving;

  /// The last change could not be saved; the stored theme is shown again.
  final bool failed;

  @override
  bool operator ==(Object other) =>
      other is ThemeChange &&
      choice == other.choice &&
      saving == other.saving &&
      failed == other.failed;

  @override
  int get hashCode => Object.hash(choice, saving, failed);
}

final themeControllerProvider = NotifierProvider<ThemeController, ThemeChange>(
  ThemeController.new,
);

/// Saves the theme of the student who chose it. Saves run one at a time, so
/// an older one can never finish after a newer one.
class ThemeController extends Notifier<ThemeChange> {
  /// Whether the stream reported the choice while its save was running.
  var _reported = false;

  /// Themes saved before the latest choice. The stream may still report them.
  final _older = <ThemePreference>{};

  @override
  ThemeChange build() {
    ref.watch(currentUidProvider);
    _older.clear();
    ref.listen(userSettingsProvider, (_, settings) {
      final choice = state.choice;
      if (choice == null || settings is! AsyncData<UserSettings>) return;
      final theme = settings.value.theme;
      if (state.saving) {
        if (theme == choice) _reported = true;
      } else if (theme == choice || !_older.contains(theme)) {
        state = const ThemeChange();
      }
    });
    return const ThemeChange();
  }

  Future<void> select(ThemePreference theme) async {
    final ref = this.ref; // Unmounted once the account changes.
    final running = state.saving;
    final shown = state.choice ?? ref.read(userSettingsProvider).value?.theme;
    if (!running && theme == shown) {
      state = ThemeChange(choice: state.choice);
      return;
    }
    state = ThemeChange(choice: theme, saving: true);
    if (running) return; // The loop below saves the latest choice.

    _older.clear();
    final SettingsRepository repository;
    try {
      repository = ref.read(settingsRepositoryProvider);
    } catch (_) {
      state = const ThemeChange(failed: true);
      return;
    }
    var saving = theme;
    while (true) {
      _reported = false;
      var failed = false;
      try {
        await repository.editSettings(
          (current) => current.copyWith(theme: saving),
        );
      } catch (_) {
        failed = true;
      }
      if (!ref.mounted) return;
      final choice = state.choice;
      // Reading the state can rebuild this controller for another account.
      if (!ref.mounted || choice == null) return;
      if (choice != saving) {
        if (!failed) _older.add(saving);
        saving = choice;
        continue;
      }
      state = ThemeChange(
        choice: failed || _reported ? null : saving,
        failed: failed,
      );
      return;
    }
  }
}
