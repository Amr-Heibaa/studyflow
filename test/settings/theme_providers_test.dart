// SFP-27 (SF-023): the stored theme, how it is applied and how it is saved.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/settings/providers/settings_providers.dart';
import 'package:studyflow/features/settings/providers/theme_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/model_fixtures.dart';
import 'settings_test_support.dart';

void main() {
  late ControlledSettings settings;
  late ProviderContainer container;

  Future<void> start({ThemePreference theme = ThemePreference.light}) async {
    settings.stored = settings.stored.copyWith(theme: theme);
    container = await settingsContainer(settings);
    container.listen(themeModeProvider, (_, _) {});
    await pumpEventQueue();
  }

  Future<void> select(ThemePreference theme) =>
      container.read(themeControllerProvider.notifier).select(theme);
  ThemeMode mode() => container.read(themeModeProvider);
  ThemeChange change() => container.read(themeControllerProvider);

  setUp(() => settings = ControlledSettings());

  for (final (stored, expected) in [
    (ThemePreference.light, ThemeMode.light),
    (ThemePreference.dark, ThemeMode.dark),
    (ThemePreference.system, ThemeMode.system),
  ]) {
    test('a stored ${stored.name} theme is applied', () async {
      await start(theme: stored);
      expect(mode(), expected);
      expect(container.read(selectedThemeProvider), stored);
    });
  }

  test('System is used while settings load', () async {
    settings.readsWait = true;
    await start(theme: ThemePreference.dark);
    expect(mode(), ThemeMode.system);
    settings.report();
    await pumpEventQueue();
    expect(mode(), ThemeMode.dark);
  });

  test('System is used when settings cannot be read, until a retry', () async {
    settings.readError = Exception('offline');
    await start(theme: ThemePreference.dark);
    expect(mode(), ThemeMode.system);
    settings.readError = null;
    container.invalidate(userSettingsOf);
    await pumpEventQueue();
    expect(mode(), ThemeMode.dark);
  });

  test('signed out, System is used and a choice is written nowhere', () async {
    await start(theme: ThemePreference.dark);
    await container.read(authRepositoryProvider).logout();
    await pumpEventQueue();
    expect(mode(), ThemeMode.system);
    await select(ThemePreference.dark);
    expect(settings.edits, isEmpty);
    expect(mode(), ThemeMode.system);
  });

  for (final theme in [ThemePreference.dark, ThemePreference.system]) {
    test('selecting ${theme.name} stores and applies it', () async {
      await start();
      await select(theme);
      await pumpEventQueue();
      expect(settings.stored.theme, theme);
      expect(container.read(selectedThemeProvider), theme);
      expect(change(), const ThemeChange());
    });
  }

  test('only the theme changes, and no new plan is needed', () async {
    settings.stored = UserSettings(
      theme: ThemePreference.light,
      sessionMinutes: 45,
      breakMinutes: 15,
      dailyLimitMinutes: 180,
      notifications: const NotificationPreferences.allEnabled().withType(
        NotificationType.exam,
        enabled: false,
      ),
      updatedAt: updatedAt,
    );
    final before = settings.stored;
    await start();
    await select(ThemePreference.dark);
    expect(settings.stored, before.copyWith(theme: ThemePreference.dark));
    expect(settings.inputRevision, 0);
  });

  test('a change made elsewhere meanwhile is kept', () async {
    await start();
    settings.manual = true;
    final saving = select(ThemePreference.dark);
    settings.stored = settings.stored.copyWith(dailyLimitMinutes: 60);
    settings.edits.single.complete();
    await saving;
    expect(settings.stored.dailyLimitMinutes, 60);
    expect(settings.stored.theme, ThemePreference.dark);
  });

  test('the choice shows at once, marked as saving', () async {
    await start();
    settings.manual = true;
    final saving = select(ThemePreference.dark);
    expect(mode(), ThemeMode.dark);
    expect(change().saving, isTrue);
    settings.edits.single.complete();
    await saving;
    expect(change().saving, isFalse);
  });

  test('a failed save returns to the stored theme and says so', () async {
    await start();
    settings.manual = true;
    final saving = select(ThemePreference.dark);
    settings.edits.single.completeError(Exception('offline'));
    await saving;
    expect(mode(), ThemeMode.light);
    expect(change(), const ThemeChange(failed: true));

    settings.manual = false;
    await select(ThemePreference.dark);
    await pumpEventQueue();
    expect(mode(), ThemeMode.dark);
    expect(change(), const ThemeChange(), reason: 'the retry worked');
  });

  test('the old theme does not flash before the stream reports', () async {
    await start();
    settings.holdReports = true;
    final modes = <ThemeMode>[];
    container.listen(themeModeProvider, (_, next) => modes.add(next));
    await select(ThemePreference.dark);
    await pumpEventQueue();
    expect(change().saving, isFalse);
    settings.report();
    await pumpEventQueue();
    expect(modes, [ThemeMode.dark]);

    // From here on the stored value counts again.
    settings.stored = settings.stored.copyWith(theme: ThemePreference.light);
    settings.report();
    await pumpEventQueue();
    expect(mode(), ThemeMode.light, reason: 'changed on another device');
  });

  test('quick changes are saved one at a time; the last one wins', () async {
    await start();
    settings.manual = true;
    final saving = select(ThemePreference.dark);
    await select(ThemePreference.light);
    await select(ThemePreference.system);
    expect(settings.edits, hasLength(1), reason: 'one save at a time');
    expect(mode(), ThemeMode.system);
    settings.edits.first.complete();
    await pumpEventQueue();
    expect(mode(), ThemeMode.system, reason: 'the first save is not shown');
    settings.edits.last.complete();
    await saving;
    expect(settings.savedThemes, [
      ThemePreference.dark,
      ThemePreference.system,
    ]);
    expect(settings.stored.theme, ThemePreference.system);
  });

  test('returning to the stored theme during a save is saved too', () async {
    await start();
    settings.manual = true;
    final saving = select(ThemePreference.dark);
    await select(ThemePreference.light);
    settings.edits.first.complete();
    await pumpEventQueue();
    settings.edits.last.complete();
    await saving;
    expect(settings.stored.theme, ThemePreference.light);
    expect(mode(), ThemeMode.light);
  });

  test('a failed first save does not drop the later choice', () async {
    await start();
    settings.manual = true;
    final saving = select(ThemePreference.dark);
    await select(ThemePreference.system);
    settings.edits.first.completeError(Exception('offline'));
    await pumpEventQueue();
    settings.edits.last.complete();
    await saving;
    expect(settings.stored.theme, ThemePreference.system);
    expect(change().failed, isFalse);
  });

  test('selecting the current theme writes nothing', () async {
    await start(theme: ThemePreference.dark);
    await select(ThemePreference.dark);
    expect(settings.edits, isEmpty);
  });

  test('a late report of an older quick change is not shown', () async {
    await start();
    settings
      ..manual = true
      ..holdReports = true;
    final modes = <ThemeMode>[];
    container.listen(themeModeProvider, (_, next) => modes.add(next));
    final saving = select(ThemePreference.dark);
    await select(ThemePreference.light);
    settings.edits.first.complete();
    await pumpEventQueue();
    final older = settings.stored;
    settings.edits.last.complete();
    await saving;
    final newer = settings.stored;
    for (final value in [older, newer]) {
      settings.stored = value;
      settings.report();
      await pumpEventQueue();
    }
    expect(modes, isEmpty, reason: 'Light stays, without a flash of Dark');
    expect(change(), const ThemeChange());
  });

  test(
    'a newer theme from another device is shown once ours was reported',
    () async {
      await start();
      settings
        ..manual = true
        ..holdReports = true;
      final saving = select(ThemePreference.dark);
      for (final theme in [ThemePreference.dark, ThemePreference.light]) {
        settings.stored = settings.stored.copyWith(theme: theme);
        settings.report();
        await pumpEventQueue();
      }
      settings.edits.single.complete();
      await saving;
      expect(change(), const ThemeChange());
      expect(mode(), ThemeMode.light);
    },
  );
}
