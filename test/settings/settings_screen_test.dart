// SFP-27 (SF-023): Settings (S25) opened from Profile, with in-memory
// repositories. No Firebase.

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/features/auth/data/auth_repository.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/auth/presentation/screens/auth_flow_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/study_availability_screen.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/notifications/presentation/screens/notification_preferences_screen.dart';
import 'package:studyflow/features/settings/presentation/screens/settings_screen.dart';
import 'package:studyflow/models/models.dart';

import '../auth/fake_auth_repository.dart';
import '../models/calendar_fake_repositories.dart';
import '../models/model_fixtures.dart';
import '../widgets/test_harness.dart';
import 'settings_test_support.dart';

final class _FailingLogout extends FakeAuthRepository {
  _FailingLogout() : super(signedIn: settingsStudent);

  @override
  Future<void> logout() async =>
      throw const AuthException(AuthErrorCode.network);
}

Future<void> _open(
  WidgetTester tester,
  ControlledSettings settings, {
  AuthRepository? auth,
  List<Override> overrides = const [],
  bool settle = true,
}) async {
  if (tester.view.physicalSize == const Size(2400, 1800)) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
  }
  await pumpStudyFlowApp(
    tester,
    auth: auth ?? FakeAuthRepository(signedIn: settingsStudent),
    overrides: [
      settingsOverride(settings),
      availabilityRepositoryProvider.overrideWithValue(
        FakeAvailabilityRepository(now: () => updatedAt),
      ),
      ...overrides,
    ],
  );
  await tester.tap(find.byKey(const Key('profileButton')).hitTestable());
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('openSettings')));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  if (settle) await tester.pumpAndSettle();
  expect(find.byType(SettingsScreen), findsOneWidget);
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

ThemePreference? _selected(WidgetTester tester) => tester
    .widget<RadioGroup<ThemePreference>>(
      find.byType(RadioGroup<ThemePreference>),
    )
    .groupValue;

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(SettingsScreen))).brightness;

void main() {
  late ControlledSettings settings;
  setUp(() => settings = ControlledSettings());

  testWidgets('shows the theme, study preferences, links and log out', (
    tester,
  ) async {
    await _open(tester, settings);
    expect(_selected(tester), ThemePreference.system);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('System default'), findsOneWidget);
    expect(find.text('50 min sessions · 10 min breaks · 4 h/day'), findsOne);
    expect(find.text('Study availability'), findsOneWidget);
    expect(find.text('Notification preferences'), findsOneWidget);
    expect(find.byKey(const Key('settingsLogout')), findsOneWidget);
  });

  testWidgets('each theme is selected, applied and stored in place', (
    tester,
  ) async {
    await _open(tester, settings);
    final navigator = tester.state(find.byType(Navigator).first);
    for (final (theme, brightness) in [
      (ThemePreference.dark, Brightness.dark),
      (ThemePreference.light, Brightness.light),
      (ThemePreference.system, Brightness.light),
    ]) {
      await _tap(tester, 'theme-${theme.name}');
      expect(_selected(tester), theme);
      expect(settings.stored.theme, theme);
      expect(_brightness(tester), brightness);
    }
    expect(tester.state(find.byType(Navigator).first), same(navigator));
    expect(settings.inputRevision, 0);
  });

  testWidgets('System follows the phone, a fixed theme does not', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await _open(tester, settings);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(_brightness(tester), Brightness.dark);
    await _tap(tester, 'theme-light');
    expect(_brightness(tester), Brightness.light);
  });

  testWidgets('a failed theme save goes back and explains itself', (
    tester,
  ) async {
    settings.manual = true;
    await _open(tester, settings);
    await tester.tap(find.byKey(const Key('theme-dark')));
    await tester.pump();
    expect(_selected(tester), ThemePreference.dark);
    expect(find.text('Saving…'), findsOneWidget);
    settings.edits.single.completeError(Exception('offline'));
    await tester.pumpAndSettle();
    expect(_selected(tester), ThemePreference.system);
    expect(_brightness(tester), Brightness.light);
    expect(find.text('Saving…'), findsNothing);
    expect(find.textContaining('Could not save your theme'), findsOneWidget);

    settings.manual = false;
    await _tap(tester, 'theme-dark');
    expect(settings.stored.theme, ThemePreference.dark);
    expect(find.textContaining('Could not save your theme'), findsNothing);
  });

  testWidgets('loading shows progress and keeps log out', (tester) async {
    settings.readsWait = true;
    await _open(tester, settings, settle: false);
    expect(find.text('Loading settings…'), findsOneWidget);
    expect(find.byType(RadioGroup<ThemePreference>), findsNothing);
    expect(find.byKey(const Key('settingsLogout')), findsOneWidget);
  });

  testWidgets('a failed load offers Retry and log out', (tester) async {
    settings.readError = Exception('offline');
    await _open(tester, settings, settle: false);
    expect(find.text('Could not load your settings'), findsOneWidget);
    expect(find.byType(RadioGroup<ThemePreference>), findsNothing);
    expect(find.byKey(const Key('settingsLogout')), findsOneWidget);
    settings
      ..readError = null
      ..stored = settings.stored.copyWith(theme: ThemePreference.dark);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(_selected(tester), ThemePreference.dark);
  });

  testWidgets('study preferences: only what changed is saved', (tester) async {
    await _open(tester, settings);
    await _tap(tester, 'studyPreferences');
    // Changed on another device while the sheet is open.
    settings.stored = settings.stored.copyWith(breakMinutes: 20);
    await _tap(tester, 'sessionChip-25');
    await _tap(tester, 'savePreferences');
    expect(find.byKey(const Key('savePreferences')), findsNothing);
    expect(find.text('Study preferences saved'), findsOneWidget);
    expect(
      find.byKey(const Key('settingsLogout')).hitTestable(),
      findsOneWidget,
      reason: 'the message must not cover log out',
    );
    expect(settings.stored.sessionMinutes, 25);
    expect(settings.stored.breakMinutes, 20);
    expect(settings.inputRevision, 1);
    expect(find.text('25 min sessions · 20 min breaks · 4 h/day'), findsOne);
  });

  testWidgets('study preferences: a failed save keeps the sheet open', (
    tester,
  ) async {
    settings.manual = true;
    await _open(tester, settings);
    await _tap(tester, 'studyPreferences');
    await _tap(tester, 'limitChip-120');
    await tester.ensureVisible(find.byKey(const Key('savePreferences')));
    await tester.tap(find.byKey(const Key('savePreferences')));
    await tester.pump();
    settings.edits.single.completeError(Exception('offline'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not save your study'), findsOneWidget);
    settings.manual = false;
    await _tap(tester, 'savePreferences');
    expect(settings.stored.dailyLimitMinutes, 120);
  });

  for (final (how, saved) in [
    ('Back', true),
    ('Back', false),
    ('a tap outside', true),
  ]) {
    testWidgets('study preferences: $how during a save keeps Settings open '
        'and tells the ${saved ? 'result' : 'failure'}', (tester) async {
      settings.manual = true;
      await _open(tester, settings);
      await _tap(tester, 'studyPreferences');
      await _tap(tester, 'sessionChip-25');
      await tester.ensureVisible(find.byKey(const Key('savePreferences')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('savePreferences')));
      await tester.pump();
      how == 'Back'
          ? await tester.binding.handlePopRoute()
          : await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      saved
          ? settings.edits.single.complete()
          : settings.edits.single.completeError(Exception('offline'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byKey(const Key('savePreferences')), findsNothing);
      expect(
        find.textContaining(
          saved ? 'Study preferences saved' : 'Could not save your study',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('study preferences: reopening during a save cannot start a '
      'second one', (tester) async {
    settings.manual = true;
    await _open(tester, settings);
    await _tap(tester, 'studyPreferences');
    await _tap(tester, 'sessionChip-25');
    await _tap(tester, 'savePreferences');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, 'studyPreferences');
    expect(find.text('Saving…'), findsOneWidget);
    await tester.tap(find.byKey(const Key('savePreferences')));
    expect(settings.edits, hasLength(1));
    settings.edits.single.complete();
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
  });

  bool chosen(WidgetTester tester, String key) =>
      tester.widget<ChoiceChip>(find.byKey(Key(key))).selected;

  testWidgets('study preferences: a sheet reopened during a save shows what '
      'was saved', (tester) async {
    settings.stored = settings.stored.copyWith(sessionMinutes: 50);
    settings.manual = true;
    await _open(tester, settings);
    await _tap(tester, 'studyPreferences');
    await _tap(tester, 'sessionChip-25');
    await _tap(tester, 'savePreferences');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, 'studyPreferences');
    settings.edits.single.complete();
    await tester.pumpAndSettle();
    expect(settings.stored.sessionMinutes, 25);
    expect(chosen(tester, 'sessionChip-25'), isTrue);
    expect(chosen(tester, 'sessionChip-50'), isFalse);
  });

  testWidgets('study preferences: Save without a change saves nothing and '
      'does not claim it did', (tester) async {
    await _open(tester, settings);
    await _tap(tester, 'studyPreferences');
    await _tap(tester, 'savePreferences');
    expect(find.byKey(const Key('savePreferences')), findsNothing);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Study preferences saved'), findsNothing);
    expect(settings.edits, isEmpty);
  });

  testWidgets('study preferences: a value picked before the last save is '
      'reported is really saved', (tester) async {
    settings.stored = settings.stored.copyWith(sessionMinutes: 50);
    settings.holdReports = true;
    await _open(tester, settings);
    await _tap(tester, 'studyPreferences');
    await _tap(tester, 'sessionChip-25');
    await _tap(tester, 'savePreferences');
    expect(settings.stored.sessionMinutes, 25);
    // The stream still says 50.
    await _tap(tester, 'studyPreferences');
    await _tap(tester, 'sessionChip-50');
    await _tap(tester, 'savePreferences');
    expect(find.text('Study preferences saved'), findsOneWidget);
    expect(settings.stored.sessionMinutes, 50);
    expect(settings.inputRevision, 2);
  });

  testWidgets('study preferences: a newer stored value updates the open '
      'sheet but keeps what the student picked', (tester) async {
    await _open(tester, settings);
    await _tap(tester, 'studyPreferences');
    await _tap(tester, 'sessionChip-25');
    settings.stored = settings.stored.copyWith(
      sessionMinutes: 60,
      breakMinutes: 20,
    );
    settings.report();
    await tester.pumpAndSettle();
    expect(chosen(tester, 'sessionChip-25'), isTrue);
    expect(chosen(tester, 'breakChip-20'), isTrue);
    await _tap(tester, 'savePreferences');
    expect(settings.stored.sessionMinutes, 25);
    expect(settings.stored.breakMinutes, 20);
    expect(settings.inputRevision, 1);
  });

  testWidgets('study preferences: an unusual stored value stays selectable', (
    tester,
  ) async {
    settings.stored = settings.stored.copyWith(sessionMinutes: 37);
    await _open(tester, settings);
    await _tap(tester, 'studyPreferences');
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('sessionChip-37')))
          .selected,
      isTrue,
    );
  });

  testWidgets('Study availability opens S15 and returns', (tester) async {
    await _open(tester, settings);
    await _tap(tester, 'studyAvailability');
    expect(find.byType(StudyAvailabilityScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('notifications open Notification Preferences (S26)', (
    tester,
  ) async {
    await _open(tester, settings);
    expect(find.text('Not available yet'), findsNothing);
    await _tap(tester, 'notificationPreferences');
    expect(find.byType(NotificationPreferencesScreen), findsOneWidget);
  });

  testWidgets('a supplied notifications screen (S26) is opened', (
    tester,
  ) async {
    await _open(
      tester,
      settings,
      overrides: [
        notificationPreferencesScreenProvider.overrideWithValue(
          (_) => const Scaffold(body: Text('S26')),
        ),
      ],
    );
    expect(find.text('Not available yet'), findsNothing);
    await _tap(tester, 'notificationPreferences');
    expect(find.text('S26'), findsOneWidget);
  });

  testWidgets('log out asks first, then returns to login', (tester) async {
    final auth = FakeAuthRepository(signedIn: settingsStudent);
    settings.stored = settings.stored.copyWith(theme: ThemePreference.dark);
    await _open(tester, settings, auth: auth);
    await _tap(tester, 'settingsLogout');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(auth.current, settingsStudent);
    expect(find.byType(SettingsScreen), findsOneWidget);

    await _tap(tester, 'settingsLogout');
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();
    expect(auth.current, isNull);
    expect(find.byType(SettingsScreen), findsNothing);
    final login = tester.element(find.byType(AuthFlowScreen));
    expect(Theme.of(login).brightness, Brightness.light);
    expect(settings.openReads, 0);
  });

  testWidgets('a failed log out is reported', (tester) async {
    await _open(tester, settings, auth: _FailingLogout());
    await _tap(tester, 'settingsLogout');
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
    expect(
      find.text(const AuthException(AuthErrorCode.network).message),
      findsOneWidget,
    );
  });

  testWidgets('leaving during a save causes no error', (tester) async {
    settings.manual = true;
    await _open(tester, settings);
    await tester.tap(find.byKey(const Key('theme-dark')));
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    settings.edits.single.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(settings.stored.theme, ThemePreference.dark);
  });

  for (final theme in [ThemePreference.light, ThemePreference.dark]) {
    testWidgets('meets accessibility guidelines (${theme.name})', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      settings.stored = settings.stored.copyWith(theme: theme);
      await _open(tester, settings);
      Future<void> check() async {
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }

      await check();
      settings.manual = true;
      await tester.tap(find.byKey(const Key('theme-system')));
      await tester.pump();
      settings.edits.single.completeError(Exception('offline'));
      await tester.pumpAndSettle();
      await check();
      await _tap(tester, 'studyPreferences');
      await check();
      handle.dispose();
    });
  }

  testWidgets('small phone with 2x text does not overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, settings);
    expect(tester.takeException(), isNull);
    await _tap(tester, 'theme-dark');
    await _tap(tester, 'studyPreferences');
    await _tap(tester, 'limitChip-360');
    await _tap(tester, 'savePreferences');
    expect(tester.takeException(), isNull);
    expect(settings.stored.dailyLimitMinutes, 360);
  });
}
