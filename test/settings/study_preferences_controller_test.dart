// SFP-27 (SF-023): saving session, break and daily-limit minutes from S25.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/settings/providers/study_preferences_controller.dart';
import 'package:studyflow/models/models.dart';

import 'settings_test_support.dart';

void main() {
  late ControlledSettings settings;
  late ProviderContainer container;

  setUp(() async {
    settings = ControlledSettings();
    container = await settingsContainer(settings);
    container.listen(studyPreferencesControllerProvider, (_, _) {});
  });

  StudyPreferencesController controller() =>
      container.read(studyPreferencesControllerProvider.notifier);
  AsyncValue<void> state() =>
      container.read(studyPreferencesControllerProvider);

  test('saves all three with one planning revision', () async {
    settings.stored = settings.stored.copyWith(theme: ThemePreference.dark);
    expect(
      await controller().save(
        sessionMinutes: 25,
        breakMinutes: 5,
        dailyLimitMinutes: 120,
      ),
      isTrue,
    );
    expect(settings.stored.sessionMinutes, 25);
    expect(settings.stored.breakMinutes, 5);
    expect(settings.stored.dailyLimitMinutes, 120);
    expect(settings.stored.theme, ThemePreference.dark);
    expect(settings.inputRevision, 1);
    expect(state(), const AsyncData<void>(null));
  });

  test('values that are not passed keep what is stored now', () async {
    settings.stored = settings.stored.copyWith(breakMinutes: 20);
    await controller().save(sessionMinutes: 25);
    expect(settings.stored.breakMinutes, 20);
  });

  test('nothing changed, nothing written', () async {
    expect(await controller().save(), isTrue);
    expect(settings.edits, isEmpty);
  });

  test('a failed save reports an error and changes no revision', () async {
    settings.manual = true;
    final saving = controller().save(sessionMinutes: 25);
    expect(state().isLoading, isTrue);
    expect(await controller().save(breakMinutes: 5), isFalse, reason: 'busy');
    settings.edits.single.completeError(Exception('offline'));
    expect(await saving, isFalse);
    expect(state().hasError, isTrue);
    expect(settings.inputRevision, 0);

    settings.manual = false;
    expect(await controller().save(sessionMinutes: 25), isTrue);
    expect(state().hasError, isFalse);
  });

  test('an out-of-range value is an error, not a crash', () async {
    expect(await controller().save(sessionMinutes: 0), isFalse);
    expect(state().error, isA<ModelValidationException>());
    expect(settings.stored.sessionMinutes, 50);
  });
}
