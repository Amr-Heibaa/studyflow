import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/calendar_enums.dart';
import '../../../models/user_settings.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/settings_repository.dart';
import 'settings_providers.dart';

/// The theme the app uses now.
final themeModeProvider = Provider<ThemeMode>(
  (ref) => switch (ref.watch(selectedThemeProvider)) {
    ThemePreference.light => ThemeMode.light,
    ThemePreference.dark => ThemeMode.dark,
    ThemePreference.system => ThemeMode.system,
  },
);

/// The theme selected in settings.
final selectedThemeProvider = Provider<ThemePreference>((ref) {
  final choice = ref.watch(themeControllerProvider.select((c) => c.choice));
  final stored = ref.watch(
    userSettingsProvider.select((settings) => settings.value?.theme),
  );
  return choice ?? stored ?? ThemePreference.system;
});

/// The progress of a theme change.
@immutable
final class ThemeChange {
  const ThemeChange({this.choice, this.saving = false, this.failed = false});

  final ThemePreference? choice;
  final bool saving;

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

/// Gives settings the theme controller.
final themeControllerProvider = NotifierProvider<ThemeController, ThemeChange>(
  ThemeController.new,
);

/// Changes and saves the theme.
class ThemeController extends Notifier<ThemeChange> {
  var _reported = false;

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

  /// Shows the new theme, then saves it.
  Future<void> select(ThemePreference theme) async {
    final ref = this.ref;
    final running = state.saving;
    final shown = state.choice ?? ref.read(userSettingsProvider).value?.theme;
    if (!running && theme == shown) {
      state = ThemeChange(choice: state.choice);
      return;
    }
    state = ThemeChange(choice: theme, saving: true);
    if (running) return;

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
