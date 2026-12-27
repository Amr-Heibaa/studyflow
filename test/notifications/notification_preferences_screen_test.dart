// SFP-33, SFP-34 (SF-029, SF-030): Notification Preferences (S26) with in-memory settings and
// a fake phone.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/notifications/presentation/screens/notification_preferences_screen.dart';
import 'package:studyflow/features/notifications/providers/reminder_providers.dart';
import 'package:studyflow/models/models.dart';

import '../auth/fake_auth_repository.dart';
import '../settings/settings_test_support.dart';
import 'fake_local_notifications.dart';

void main() {
  late ControlledSettings settings;
  late FakeLocalNotifications phone;
  setUp(() {
    settings = ControlledSettings();
    phone = FakeLocalNotifications();
  });

  Future<void> open(
    WidgetTester tester, {
    ThemeData? theme,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository(signedIn: settingsStudent),
          ),
          settingsOverride(settings),
          localNotificationsProvider.overrideWithValue(phone),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const NotificationPreferencesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder key(String name) => find.byKey(Key(name));
  Future<void> tap(WidgetTester tester, String name) async {
    await tester.ensureVisible(key(name));
    await tester.pump(); // Lays out the new scroll position.
    await tester.tap(key(name));
    await tester.pumpAndSettle();
  }

  bool isOn(WidgetTester tester, NotificationType type) =>
      tester.widget<SwitchListTile>(key('notify-${type.name}')).value;
  int lead(WidgetTester tester) =>
      NotificationPreferences.leadMinutesChoices.singleWhere(
        (m) => tester.widget<ChoiceChip>(key('leadChip-$m')).selected,
      );

  const types = [
    NotificationType.deadline,
    NotificationType.exam,
    NotificationType.classReminder,
    NotificationType.studySession,
    NotificationType.missedSession,
  ];

  testWidgets('shows what is stored', (tester) async {
    settings.stored = settings.stored.copyWith(
      notifications: settings.stored.notifications
          .withType(NotificationType.classReminder, enabled: false)
          .withLeadMinutes(2880),
    );
    await open(tester);
    for (final type in types) {
      expect(isOn(tester, type), type != NotificationType.classReminder);
    }
    expect(lead(tester), 2880);
    expect(find.byType(SwitchListTile), findsNWidgets(types.length));
    // One switch for both alerts, so it has to name both.
    expect(find.text('Missed session and overdue task alerts'), findsOneWidget);
    expect(
      find.text(
        'About 15 minutes after a session ends without a log or a task passes '
        'its deadline',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Quizzes and exams get no overdue alert.'),
      findsOneWidget,
    );
    for (final label in ['1 hour', '1 day', '2 days', '1 week']) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('each switch saves only itself, never the planning revision', (
    tester,
  ) async {
    await open(tester);
    final before = settings.stored;
    var expected = before.notifications;
    for (final type in types) {
      await tap(tester, 'notify-${type.name}');
      expected = expected.withType(type, enabled: false);
      expect(isOn(tester, type), isFalse);
      expect(settings.stored, before.copyWith(notifications: expected));
    }
    await tap(tester, 'notify-exam');
    expect(
      settings.stored.notifications.isEnabled(NotificationType.exam),
      isTrue,
    );
    expect(settings.inputRevision, 0);
  });

  testWidgets('one lead time for deadlines and exams', (tester) async {
    await open(tester);
    expect(lead(tester), 1440);
    for (final minutes in NotificationPreferences.leadMinutesChoices) {
      await tap(tester, 'leadChip-$minutes');
      expect(lead(tester), minutes);
      for (final type in NotificationPreferences.leadTimeTypes) {
        expect(settings.stored.notifications.leadMinutes(type), minutes);
      }
    }
    expect(settings.inputRevision, 0);
  });

  testWidgets('keeps what another device changed meanwhile', (tester) async {
    settings.holdReports = true;
    await open(tester);
    // Stored elsewhere; this screen still shows the old values.
    settings.stored = settings.stored.copyWith(
      theme: ThemePreference.dark,
      notifications: settings.stored.notifications
          .withType(NotificationType.deadline, enabled: false)
          .withLeadMinutes(60),
    );
    await tap(tester, 'notify-exam');
    final stored = settings.stored;
    expect(stored.theme, ThemePreference.dark);
    expect(stored.notifications.isEnabled(NotificationType.deadline), isFalse);
    expect(stored.notifications.isEnabled(NotificationType.exam), isFalse);
    expect(stored.notifications.leadMinutes(NotificationType.exam), 60);
  });

  testWidgets('a saved change stays visible until the stream reports it', (
    tester,
  ) async {
    settings.holdReports = true;
    await open(tester);
    await tap(tester, 'notify-exam');
    expect(isOn(tester, NotificationType.exam), isFalse);
    settings.report();
    await tester.pumpAndSettle();
    expect(isOn(tester, NotificationType.exam), isFalse);
    // From now on a change made elsewhere counts.
    settings.stored = settings.stored.copyWith(
      notifications: const NotificationPreferences.allEnabled(),
    );
    settings.report();
    await tester.pumpAndSettle();
    expect(isOn(tester, NotificationType.exam), isTrue);
  });

  testWidgets(
    'a change undone elsewhere before it was reported is not hidden',
    (tester) async {
      settings.holdReports = true;
      await open(tester);
      final before = settings.stored;
      await tap(tester, 'notify-exam');
      expect(isOn(tester, NotificationType.exam), isFalse);
      // Another phone switches it on again; the stream reports only the result.
      settings.stored = before.copyWith(
        updatedAt: before.updatedAt.add(const Duration(minutes: 1)),
      );
      settings.report();
      await tester.pumpAndSettle();
      expect(isOn(tester, NotificationType.exam), isTrue);
    },
  );

  testWidgets('says above the switches that times are approximate', (
    tester,
  ) async {
    await open(tester);
    final note = find.textContaining('Reminder times are approximate');
    expect(note, findsOneWidget);
    expect(
      tester.getBottomLeft(note).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('notify-deadline'))).dy),
    );
    final text = tester.widget<Text>(note).data!;
    expect(text, contains('after a class or study session has started'));
    // No maximum delay is promised.
    expect(text, isNot(matches(RegExp(r'\d'))));
    expect(find.text('About 15 minutes before each class'), findsOneWidget);
    expect(
      find.text('About 10 minutes before a planned session'),
      findsOneWidget,
    );
  });

  testWidgets('waits for the save and explains a failed one', (tester) async {
    settings.manual = true;
    await open(tester);
    await tester.tap(key('notify-exam'));
    await tester.pump();
    expect(isOn(tester, NotificationType.exam), isFalse);
    expect(find.text('Saving…'), findsOneWidget);
    await tester.tap(key('notify-deadline'), warnIfMissed: false);
    await tester.tap(key('leadChip-60'), warnIfMissed: false);
    await tester.pump();
    expect(settings.edits, hasLength(1));

    settings.edits.single.completeError(Exception('offline'));
    await tester.pumpAndSettle();
    expect(isOn(tester, NotificationType.exam), isTrue);
    expect(find.textContaining('Could not save your reminders'), findsOne);
    // On the first page of the screen, where the switches are.
    expect(find.textContaining('Could not save').hitTestable(), findsOne);
    settings.manual = false;
    await tap(tester, 'notify-exam');
    expect(isOn(tester, NotificationType.exam), isFalse);
    expect(find.textContaining('Could not save'), findsNothing);
  });

  testWidgets('loading, and a failed read with Retry', (tester) async {
    settings.readError = Exception('offline');
    await open(tester);
    expect(find.text('Could not load your settings'), findsOneWidget);
    settings.readError = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsNWidgets(types.length));
  });

  group('permission', () {
    testWidgets('allowed: no notice', (tester) async {
      await open(tester);
      expect(key('notificationsBlocked'), findsNothing);
      expect(phone.requests, 0);
    });

    testWidgets('a phone without reminders says so', (tester) async {
      phone
        ..supportsOwners = false
        ..allowed = false;
      await open(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NotificationPreferencesScreen)),
      );
      await container.read(reminderSchedulerProvider).switchAccount('uid');
      container.invalidate(remindersSupportedProvider);
      await tester.pumpAndSettle();
      expect(key('remindersUnsupported'), findsOneWidget);
      expect(key('notificationsBlocked'), findsNothing);
    });

    testWidgets('granted on request: the notice goes', (tester) async {
      phone.allowed = false;
      await open(tester);
      expect(key('notificationsBlocked'), findsOneWidget);
      await tap(tester, 'allowNotifications');
      expect(phone.requests, 1);
      expect(key('notificationsBlocked'), findsNothing);
    });

    testWidgets('denied: the settings still work and lead to the phone', (
      tester,
    ) async {
      phone
        ..allowed = false
        ..grants = false;
      await open(tester);
      await tap(tester, 'allowNotifications');
      expect(find.text('Open phone settings'), findsOneWidget);
      await tap(tester, 'notify-exam');
      expect(isOn(tester, NotificationType.exam), isFalse);
      await tap(tester, 'allowNotifications');
      expect((phone.requests, phone.settingsOpened), (1, 1));

      // Allowed there; the student comes back.
      phone.allowed = true;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(key('notificationsBlocked'), findsNothing);
    });
  });

  for (final (name, theme) in [
    ('light', AppTheme.light()),
    ('dark', AppTheme.dark()),
  ]) {
    testWidgets('fits a phone with large text and is accessible: $name', (
      tester,
    ) async {
      phone.allowed = false;
      final handle = tester.ensureSemantics();
      await open(tester, theme: theme);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();
      await open(tester, theme: theme, textScale: 2);
      expect(tester.takeException(), isNull);
    });
  }
}
