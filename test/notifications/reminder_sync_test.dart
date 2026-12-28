// SFP-33, SFP-34 (SF-029, SF-030): the real app keeps the phone's reminders in step with the
// signed-in student (D-044, D-049). Two synthetic accounts, a fake phone.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/app/shell_destinations.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/notifications/data/reminder_scheduler.dart';
import 'package:studyflow/features/notifications/providers/reminder_providers.dart';
import 'package:studyflow/features/settings/presentation/screens/settings_screen.dart';
import 'package:studyflow/models/models.dart';

import '../account_isolation/account_fixtures.dart';

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  late TwoAccounts accounts;

  Future<void> start(WidgetTester tester, {bool settle = true}) async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        retry: (_, _) => null,
        overrides: accounts.overrides,
        child: const StudyFlowApp(),
      ),
    );
    // A loading spinner never settles.
    if (settle) await tester.pumpAndSettle();
    if (!settle) await tester.pump(const Duration(seconds: 1));
  }

  setUp(() => accounts = TwoAccounts(signedIn: accountA));

  /// Bodies of all reminders on the phone, in no special order: classes are in
  /// "Hall A" or "Hall B".
  String onPhone() => ([
    for (final alarm in [
      ...accounts.phone.alarms.values,
      ...accounts.phone.visible.values,
    ])
      '${alarm.title} ${alarm.body} ${alarm.payload}',
  ]..sort()).join('\n');

  void resume(WidgetTester tester) {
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
  }

  testWidgets('sets the reminders of the student at app start', (tester) async {
    await start(tester);
    expect(onPhone(), contains('Hall A'));
    expect(accounts.phone.log, isNot(contains('cancelAll')));
  });

  testWidgets('logout clears them without waiting for a frame', (tester) async {
    await start(tester);
    accounts.phone.deliver(accounts.phone.alarms.keys.first);
    await accounts.signOut();
    await tester.idle();
    expect(onPhone(), isEmpty);
    await tester.pumpAndSettle();
    expect(onPhone(), isEmpty);
  });

  Future<void> logOut(WidgetTester tester) async {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(StudyFlowApp)),
    );
    final result = container.listen(authControllerProvider, (_, _) {});
    addTearDown(result.close);
    unawaited(container.read(authControllerProvider.notifier).logout());
    await tester.pump();
  }

  testWidgets('Log out signs out only when Android refuses the account', (
    tester,
  ) async {
    await start(tester);
    final phone = accounts.phone;
    expect(phone.allowedOwner, 'uid-a');
    String? atSignOut = 'not signed out';
    var leftAtSignOut = 'not signed out';
    accounts.auth.watchAuthState().listen((user) {
      if (user != null) return;
      atSignOut = phone.allowedOwner;
      leftAtSignOut = onPhone();
    });
    await tester.pump();
    await logOut(tester);
    await tester.pumpAndSettle();
    expect(atSignOut, isNull);
    expect(leftAtSignOut, isEmpty);
    expect(onPhone(), isEmpty);
    expect(find.byType(AppShell), findsNothing);
  });

  testWidgets('a kill before that leaves the student signed in', (
    tester,
  ) async {
    await start(tester);
    accounts.phone.callsUntilDeath = 0;
    await logOut(tester);
    await tester.pump(accountGuardLimit);
    await tester.pump(reminderCleanUpLimit);
    expect(accounts.auth.current?.uid, 'uid-a');
  });

  // Refused by Android (an Exception or an Error), or by the sign-out itself.
  // The clean-up of the reminders is as important as the refusal.
  for (final (index, name) in [
    'exception',
    'error',
    'clean-up',
    'clean-up error',
    'part of the clean-up',
    'sign-out',
    'sign-out error',
  ].indexed) {
    testWidgets('a failed logout ($name) keeps the student signed in with '
        'reminders, and can be repeated', (tester) async {
      await start(tester);
      final phone = accounts.phone;
      final before = onPhone();
      switch (index) {
        case 0:
          phone.allowOnlyError = PlatformException(code: 'busy');
        case 1:
          phone.allowOnlyError = StateError('busy');
        case 2:
          phone.cancelAllError = PlatformException(code: 'busy');
        case 3:
          phone.cancelAllError = StateError('busy');
        case 4:
          phone
            ..cancelAllError = PlatformException(code: 'busy')
            ..cancelsPartly = true;
        case 5:
          accounts.auth.logoutError = Exception('offline');
        case _:
          accounts.auth.logoutError = StateError('offline');
      }
      // Twice: a failed attempt must not make the next one unsafe.
      for (var attempt = 1; attempt <= 2; attempt++) {
        await logOut(tester);
        await tester.pumpAndSettle();
        expect(accounts.auth.logoutCalls, index < 5 ? 0 : attempt);
        expect(accounts.auth.current?.uid, 'uid-a');
        expect(find.byType(AppShell), findsOneWidget);
        if (index >= 2) {
          expect(phone.allowedOwner, 'uid-a');
          expect(onPhone(), before);
        }
      }
      phone.allowOnlyError = phone.cancelAllError = null;
      accounts.auth.logoutError = null;

      await logOut(tester);
      await tester.pumpAndSettle();
      expect(accounts.auth.current, isNull);
      expect(phone.allowedOwner, isNull);
      expect(onPhone(), isEmpty);
    });
  }

  // Without the student's data there is no new plan, so the last one has to
  // come back.
  for (final mode in [ReadMode.waiting, ReadMode.failing]) {
    testWidgets('a failed sign-out restores the reminders while the data is '
        '${mode.name}', (tester) async {
      await start(tester);
      final before = onPhone();
      expect(before, contains('Hall A'));
      accounts.a.classesMode = mode;
      ProviderScope.containerOf(tester.element(find.byType(StudyFlowApp)))
          .invalidate(timetableClassesOf);
      await tester.pump();

      accounts.auth.logoutError = Exception('offline');
      await logOut(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(accounts.phone.log, contains('cancelAll'));
      expect(accounts.auth.current?.uid, 'uid-a');
      expect(accounts.phone.allowedOwner, 'uid-a');
      expect(onPhone(), before);

      // The restored ones are protected like any other.
      accounts.auth.logoutError = null;
      await logOut(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(accounts.auth.current, isNull);
      expect(accounts.phone.allowedOwner, isNull);
      expect(onPhone(), isEmpty);
    });
  }

  testWidgets('a failed logout is shown when the account setup failed', (
    tester,
  ) async {
    accounts.auth.failSetupTimes = 1;
    await start(tester);
    accounts.phone.allowOnlyError = PlatformException(code: 'busy');
    await tester.tap(find.byKey(const Key('setupSignOut')));
    await tester.pumpAndSettle();
    expect(accounts.auth.current?.uid, 'uid-a');
    accounts.phone.allowOnlyError = null;
    await tester.tap(find.text('Try again').last);
    await tester.pumpAndSettle();
    expect(accounts.auth.current, isNull);
  });

  Finder notProtected() => find.text(AuthErrorCode.accountNotProtected.message);

  /// Android did not let the student have the reminders back either.
  Finder notRestored() => find.text(AuthErrorCode.remindersNotRestored.message);

  /// Taps Log out in Settings (S25) and confirms. Does not wait for the end.
  Future<void> tapLogOut(WidgetTester tester) async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
    await tester.pumpAndSettle();
    final button = find.byKey(const Key('settingsLogout'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('Android does not answer: the logout ends in time, can be '
      'repeated, and runs once at a time', (tester) async {
    await start(tester);
    final phone = accounts.phone..allowOnlyGate = Completer<void>();
    final before = phone.allowOnlyCalls;
    await tapLogOut(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.bySemanticsLabel('Logging out'), findsOneWidget);
    // Another request while this one runs, and a tap or Back meanwhile.
    await logOut(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.binding.handlePopRoute();
    await tester.pump(accountGuardLimit - const Duration(seconds: 2));
    expect(phone.allowOnlyCalls, before + 1);
    expect(find.bySemanticsLabel('Logging out'), findsOneWidget);
    expect(notProtected(), findsNothing);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump(reminderCleanUpLimit);
    await tester.pumpAndSettle();
    expect(notRestored(), findsOneWidget);
    expect(find.bySemanticsLabel('Logging out'), findsNothing);
    expect(accounts.auth.current?.uid, 'uid-a');

    // The late answers of Android change nothing.
    phone.allowOnlyGate!.complete();
    phone.allowOnlyGate = null;
    await tester.pumpAndSettle();
    expect(accounts.auth.current?.uid, 'uid-a');
    expect(phone.allowedOwner, 'uid-a');
    expect(onPhone(), contains('Hall A'));

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(accounts.auth.current, isNull);
    expect(phone.allowedOwner, isNull);
    expect(onPhone(), isEmpty);
    expect(find.byType(AppShell), findsNothing);
  });

  testWidgets('a clean-up that takes too long stops the logout; its late end '
      'and a retry are safe', (tester) async {
    await start(tester);
    final phone = accounts.phone;
    final before = onPhone();
    final gate = phone.cancelAllGate = Completer<void>();
    await tapLogOut(tester);
    expect(phone.allowedOwner, isNull);
    await tester.pump(reminderCleanUpLimit - const Duration(milliseconds: 100));
    expect(find.bySemanticsLabel('Logging out'), findsOneWidget);
    // It ends after the limit, while the reminders are being set again.
    await tester.pump(const Duration(milliseconds: 100));
    await logOut(tester);
    expect(accounts.auth.logoutCalls, 0);
    phone.cancelAllGate = null;
    gate.complete();
    await tester.pumpAndSettle();
    expect(accounts.auth.logoutCalls, 0);
    expect(accounts.auth.current?.uid, 'uid-a');
    expect(notProtected(), findsOneWidget);
    expect(phone.allowedOwner, 'uid-a');
    expect(onPhone(), before);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(accounts.auth.logoutCalls, 1);
    expect(accounts.auth.current, isNull);
    expect(onPhone(), isEmpty);
  });

  testWidgets('the student is told when the reminders did not come back, and '
      'leaving the app sets them', (tester) async {
    await start(tester);
    final phone = accounts.phone;
    final before = onPhone();
    final gate = phone.cancelAllGate = Completer<void>();
    await tapLogOut(tester);
    await tester.pump(reminderCleanUpLimit);
    await tester.pump(reminderCleanUpLimit);
    await tester.pumpAndSettle();
    expect(notRestored(), findsOneWidget);
    expect(accounts.auth.logoutCalls, 0);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    phone.cancelAllGate = null;
    gate.complete();
    resume(tester);
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
    expect(phone.allowedOwner, 'uid-a');
    expect(onPhone(), before);
  });

  testWidgets('a channel that does not come back after a failed logout: the '
      'student is told, and reopening the app sets the reminders once', (
    tester,
  ) async {
    await start(tester);
    final phone = accounts.phone;
    final before = onPhone();
    accounts.auth.logoutError = Exception('offline');
    phone.losesChannel = true;
    await tapLogOut(tester);
    await tester.pumpAndSettle();
    expect(notRestored(), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(notRestored(), findsOneWidget);
    expect(accounts.auth.logoutCalls, 2);
    expect(accounts.auth.current?.uid, 'uid-a');
    expect(onPhone(), isEmpty);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    phone.losesChannel = false;
    resume(tester);
    await tester.pumpAndSettle();
    resume(tester);
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
    expect(phone.allowedOwner, 'uid-a');
    expect(onPhone(), before);

    accounts.auth.logoutError = null;
    await logOut(tester);
    await tester.pumpAndSettle();
    await accounts.signIn(accounts.b);
    await tester.pumpAndSettle();
    expect(phone.allowedOwner, 'uid-b');
    expect(onPhone(), contains('Hall B'));
    expect(onPhone(), isNot(contains('Hall A')));
  });

  testWidgets('the 3 seconds are for the clean-up alone: a slow answer about '
      'the channel before it has the limit of the whole logout', (
    tester,
  ) async {
    await start(tester);
    final phone = accounts.phone;
    final channel = phone.allowOnlyGate = Completer<void>();
    final cleanUp = phone.cancelAllGate = Completer<void>();
    await tapLogOut(tester);
    await tester.pump(reminderCleanUpLimit + const Duration(seconds: 2));
    phone.allowOnlyGate = null;
    channel.complete();
    await tester.pump(reminderCleanUpLimit - const Duration(seconds: 1));
    expect(find.bySemanticsLabel('Logging out'), findsOneWidget);
    phone.cancelAllGate = null;
    cleanUp.complete();
    await tester.pumpAndSettle();
    expect(accounts.auth.current, isNull);
    expect(onPhone(), isEmpty);
  });

  testWidgets('a session that ends while the reminders come back, then B', (
    tester,
  ) async {
    await start(tester);
    final phone = accounts.phone;
    accounts.auth.logoutError = Exception('offline');
    final gate = phone.gate = Completer<void>();
    await logOut(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(accounts.auth.current?.uid, 'uid-a');
    accounts.auth.logoutError = null;
    await accounts.signOut();
    await accounts.signIn(accounts.b);
    phone.gate = null;
    gate.complete();
    await tester.pumpAndSettle();
    expect(phone.allowedOwner, 'uid-b');
    expect(onPhone(), contains('Hall B'));
    expect(onPhone(), isNot(contains('Hall A')));
  });

  testWidgets('Not now keeps the student signed in and the app usable', (
    tester,
  ) async {
    await start(tester);
    accounts.phone.allowOnlyError = PlatformException(code: 'busy');
    await tapLogOut(tester);
    await tester.pumpAndSettle();
    accounts.phone.allowOnlyError = null;
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
    resume(tester);
    await tester.pumpAndSettle();
    expect(accounts.phone.allowedOwner, 'uid-a');
    expect(onPhone(), contains('Hall A'));
  });

  testWidgets('a session that ends while the error is open shows a clean '
      'login screen', (tester) async {
    await start(tester);
    accounts.phone.allowOnlyError = PlatformException(code: 'busy');
    await tapLogOut(tester);
    await tester.pumpAndSettle();
    expect(notRestored(), findsOneWidget);
    await accounts.signOut();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('loginEmail')), findsOneWidget);
    expect(notRestored(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // The account was disabled or its session revoked: no logout ran.
  for (final registers in [false, true]) {
    testWidgets('after a session that ended by itself nobody can '
        '${registers ? 'register' : 'log in'} before A is refused', (
      tester,
    ) async {
      await start(tester);
      final phone = accounts.phone
        ..allowOnlyError = PlatformException(code: 'busy');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(StudyFlowApp)),
      );
      await accounts.signOut();
      await tester.pumpAndSettle();
      expect(phone.allowedOwner, 'uid-a', reason: 'Android did not do it');

      String? atSignIn = 'not signed in';
      accounts.auth.watchAuthState().listen((user) {
        if (user != null) atSignIn = phone.allowedOwner;
      });
      final result = container.listen(authControllerProvider, (_, _) {});
      addTearDown(result.close);
      final controller = container.read(authControllerProvider.notifier);
      Future<void> enter() => registers
          ? controller.register(
              fullName: 'New Student',
              email: 'new@example.test',
              password: syntheticPassword,
            )
          : controller.login(
              email: accountB.email,
              password: syntheticPassword,
            );
      await enter();
      await tester.pumpAndSettle();
      expect(accounts.auth.current, isNull);
      expect(notProtected(), findsOneWidget);

      phone.allowOnlyError = null;
      if (registers) {
        // Only the order matters: this new account has no test data.
        accounts.auth.gate = Completer<void>();
        enter().ignore();
        await tester.pump();
        expect(phone.allowedOwner, isNull);
        expect(accounts.auth.current, isNull);
        return;
      }
      await enter();
      await tester.pumpAndSettle();
      expect(atSignIn, isNull);
      expect(accounts.auth.current?.uid, 'uid-b');
      expect(onPhone(), contains('Hall B'));
      expect(onPhone(), isNot(contains('Hall A')));
    });
  }

  testWidgets('a wrong password after that keeps A refused', (tester) async {
    await start(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(StudyFlowApp)),
    );
    await accounts.signOut();
    await tester.pumpAndSettle();
    final result = container.listen(authControllerProvider, (_, _) {});
    addTearDown(result.close);
    await container
        .read(authControllerProvider.notifier)
        .login(email: accountB.email, password: 'wrong');
    await tester.pumpAndSettle();
    expect(
      authErrorMessage(result.read().error!),
      AuthErrorCode.invalidCredentials.message,
    );
    expect(accounts.phone.allowedOwner, isNull);
    expect(onPhone(), isEmpty);
  });

  testWidgets('Android 7: login, logout and a switch work, no reminder is '
      'ever set', (tester) async {
    accounts.phone.supportsOwners = false;
    await start(tester);
    expect(find.byType(AppShell), findsOneWidget);
    // A failed logout is not blamed on reminders that this phone never has.
    accounts.auth.logoutError = const AuthException(AuthErrorCode.network);
    await tapLogOut(tester);
    await tester.pumpAndSettle();
    expect(find.text(AuthErrorCode.network.message), findsOneWidget);
    accounts.auth.logoutError = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(accounts.auth.current, isNull);
    expect(notProtected(), findsNothing);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(StudyFlowApp)),
    );
    await container
        .read(authControllerProvider.notifier)
        .login(email: accountB.email, password: syntheticPassword);
    await tester.pumpAndSettle();
    expect(accounts.auth.current?.uid, 'uid-b');
    expect(find.byType(AppShell), findsOneWidget);
    resume(tester);
    await tester.pumpAndSettle();
    expect(accounts.phone.log, isNot(contains(startsWith('schedule'))));
    expect(onPhone(), isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final hidden in [false, true]) {
    testWidgets('one delivered after the logout goes '
        '${hidden ? 'when the app is hidden' : 'a little later'}', (
      tester,
    ) async {
      await start(tester);
      final phone = accounts.phone;
      final late = phone.alarms.values.firstWhere((a) => a.weekly);
      await accounts.signOut();
      await tester.pumpAndSettle();
      phone.visible[1] = phone.alarms[1] = late;
      if (hidden) {
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await tester.idle();
      } else {
        await tester.pump(lateDeliveryCheck);
      }
      expect(onPhone(), isEmpty);
      if (hidden) resume(tester);
    });
  }

  for (final viaSignOut in [true, false]) {
    testWidgets(
      'B gets only B, ${viaSignOut ? 'after a logout' : 'directly'}',
      (tester) async {
        await start(tester);
        if (viaSignOut) {
          await accounts.signOut();
          await tester.pumpAndSettle();
        }
        accounts.b.mode = ReadMode.waiting;
        await accounts.signIn(accounts.b);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(onPhone(), isEmpty, reason: 'B is loading');
        accounts.a.deliver();
        await tester.pump(const Duration(seconds: 1));
        expect(onPhone(), isEmpty, reason: 'A answered late');
        accounts.b
          ..mode = ReadMode.data
          ..deliver();
        await tester.pumpAndSettle();
        expect(onPhone(), contains('Hall B'));
        expect(onPhone(), isNot(contains('Hall A')));
        expect(onPhone(), isNot(contains('uid-a')));
      },
    );
  }

  testWidgets('a logout while reminders are being set leaves none', (
    tester,
  ) async {
    final gate = accounts.phone.gate = Completer<void>();
    await start(tester);
    await accounts.signOut();
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    expect(onPhone(), isEmpty);
    expect(accounts.phone.log.last, 'cancelAll');
  });

  testWidgets('a failed or loading read removes nothing', (tester) async {
    await start(tester);
    final before = onPhone();
    for (final mode in [ReadMode.failing, ReadMode.waiting]) {
      accounts.a.mode = mode;
      await start(tester, settle: mode != ReadMode.waiting);
      expect(onPhone(), before, reason: mode.name);
    }
  });

  testWidgets('a resume reads failed data again', (tester) async {
    accounts.a.mode = ReadMode.failing;
    await start(tester);
    expect(onPhone(), isEmpty);
    accounts.a.mode = ReadMode.data;
    resume(tester);
    await tester.pumpAndSettle();
    expect(onPhone(), contains('Hall A'));
  });

  testWidgets(
    'an unknown time zone keeps the reminders until it is corrected',
    (tester) async {
      // Only the reminders: without the tabs, which use the zone as well.
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: accounts.overrides,
          child: Consumer(
            builder: (_, ref, _) {
              ref.watch(reminderSyncProvider);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = onPhone();
      accounts.a
        ..zone = 'Africa/Cario'
        ..deliver();
      await tester.pumpAndSettle();
      resume(tester);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(onPhone(), before);

      accounts.a
        ..zone = 'Asia/Tokyo'
        ..deliver();
      await tester.pumpAndSettle();
      expect(onPhone(), contains('Asia/Tokyo'));
    },
  );

  testWidgets('a type switched off is cancelled, also under another screen', (
    tester,
  ) async {
    await start(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
    await tester.pumpAndSettle();
    accounts.a.notifications = accounts.a.notifications.withType(
      NotificationType.classReminder,
      enabled: false,
    );
    accounts.a.deliver();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(onPhone(), isNot(contains('Hall A')));
  });

  group('missed and overdue alerts', () {
    int idOf(String title) => accounts.phone.alarms.entries
        .singleWhere((e) => e.value.title.startsWith(title))
        .key;
    ShellTab tab(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(StudyFlowApp)))
            .read(shellTabProvider);

    testWidgets('are set in advance, so Android shows them without the app', (
      tester,
    ) async {
      await start(tester);
      final session = isolationNow.add(const Duration(minutes: 30));
      expect(
        accounts.phone.alarms[idOf('Missed session')]!.at,
        session.add(const Duration(minutes: 15)),
      );
      expect(
        accounts.phone.alarms[idOf('Overdue')]!.at,
        accounts.a.task.deadline.add(const Duration(minutes: 15)),
      );
    });

    for (final (name, change) in [
      ('logged', (AccountData a) => a.sessionStatus = SessionStatus.completed),
      (
        'replaced by a newly accepted plan',
        (AccountData a) =>
            a.lastAcceptedAt = isolationNow.add(const Duration(hours: 1)),
      ),
      (
        'followed by switching the alerts off',
        (AccountData a) => a.notifications = a.notifications.withType(
          NotificationType.missedSession,
          enabled: false,
        ),
      ),
    ]) {
      testWidgets('a missed session that is $name loses its alert, also a '
          'shown one', (tester) async {
        for (final shown in [false, true]) {
          accounts = TwoAccounts(signedIn: accountA);
          await start(tester);
          if (shown) accounts.phone.deliver(idOf('Missed session'));
          expect(onPhone(), contains('Missed session'));
          change(accounts.a);
          accounts.a.deliver();
          await tester.pumpAndSettle();
          expect(onPhone(), isNot(contains('Missed session')));
          // The class is still reminded.
          expect(onPhone(), contains('Hall A'));
        }
      });
    }

    for (final (name, change) in [
      (
        'completed',
        (AccountData a) => a.taskEdit = (task) => task.copyWith(
          status: AcademicTaskStatus.completed,
          completedAt: isolationNow,
        ),
      ),
      (
        'deleted',
        (AccountData a) =>
            a.taskEdit = (task) => task.copyWith(deletedAt: isolationNow),
      ),
      (
        'now a quiz',
        (AccountData a) =>
            a.taskEdit = (task) => task.copyWith(type: AcademicTaskType.quiz),
      ),
      (
        'followed by switching the alerts off',
        (AccountData a) => a.notifications = a.notifications.withType(
          NotificationType.missedSession,
          enabled: false,
        ),
      ),
    ]) {
      testWidgets('an overdue task that is $name loses its alert, also a shown '
          'one', (tester) async {
        for (final shown in [false, true]) {
          accounts = TwoAccounts(signedIn: accountA);
          await start(tester);
          if (shown) accounts.phone.deliver(idOf('Overdue'));
          expect(onPhone(), contains('Overdue'));
          change(accounts.a);
          accounts.a.deliver();
          await tester.pumpAndSettle();
          expect(onPhone(), isNot(contains('Overdue')));
          expect(onPhone(), contains('Hall A'));
        }
      });
    }

    testWidgets('a new deadline removes the shown alert and sets the next', (
      tester,
    ) async {
      await start(tester);
      final id = idOf('Overdue');
      accounts.now = accounts.a.task.deadline.add(const Duration(minutes: 20));
      accounts.phone.deliver(id);
      final deadline = accounts.now.add(const Duration(days: 3));
      accounts.a.taskEdit = (task) => task.copyWith(deadline: deadline);
      accounts.a.deliver();
      await tester.pumpAndSettle();
      expect(accounts.phone.visible, isNot(contains(id)));
      expect(
        accounts.phone.alarms[id]!.at,
        deadline.add(const Duration(minutes: 15)),
      );
    });

    // It gives no answer while a change made offline is not sent yet.
    for (final mode in [ReadMode.waiting, ReadMode.failing]) {
      testWidgets('all follow the data while the planner state is '
          '${mode.name}', (tester) async {
        await start(tester);
        accounts.phone.deliver(idOf('Missed session'));
        accounts.a
          ..plannerStateMode = mode
          ..notifications = accounts.a.notifications.withType(
            NotificationType.classReminder,
            enabled: false,
          );
        // A new run of the app. The Planner tab may be loading.
        await start(tester, settle: false);
        expect(onPhone(), isNot(contains('Lecture')));
        expect(onPhone(), contains('Missed session'));
        expect(onPhone(), contains('Overdue'));
      });
    }

    testWidgets('what changed on another device applies at the next start or '
        'resume', (tester) async {
      for (final restarts in [true, false]) {
        accounts = TwoAccounts(signedIn: accountA);
        await start(tester);
        accounts.phone.deliver(idOf('Overdue'));
        // Android keeps showing it: this phone does not know yet.
        accounts.a.taskEdit = (task) => task.copyWith(
          status: AcademicTaskStatus.completed,
          completedAt: isolationNow,
        );
        expect(onPhone(), contains('Overdue'));
        if (restarts) {
          await start(tester);
        } else {
          resume(tester);
          accounts.a.deliver(); // Firestore connects again.
          await tester.pumpAndSettle();
        }
        expect(onPhone(), isNot(contains('Overdue')), reason: '$restarts');
        expect(onPhone(), isNot(contains('Missed session')));
      }
    });

    testWidgets('one is set until its time, not afterwards', (tester) async {
      final due = isolationNow.add(const Duration(minutes: 45));
      for (final (now, isSet) in [
        (due.subtract(const Duration(milliseconds: 1)), true),
        (due, false),
      ]) {
        accounts = TwoAccounts(signedIn: accountA)..now = now;
        await start(tester);
        expect(
          accounts.phone.titles.any((t) => t.startsWith('Missed session')),
          isSet,
          reason: '$now',
        );
      }
    });

    testWidgets('a new plan, new data and a new start repeat none', (
      tester,
    ) async {
      int count(String title) => [
        ...accounts.phone.alarms.values,
        ...accounts.phone.visible.values,
      ].where((alarm) => alarm.title.startsWith(title)).length;
      await start(tester);
      final missed = idOf('Missed session');
      accounts
        ..now = isolationNow.add(const Duration(hours: 1))
        ..phone.deliver(missed);
      for (var i = 0; i < 3; i++) {
        accounts.a.deliver();
        await tester.pumpAndSettle();
        await start(tester);
      }
      expect(count('Missed session'), 1);
      expect(count('Overdue'), 1);

      // The student accepts a plan with a new session for the same task.
      final next = accounts.now.add(const Duration(hours: 2));
      accounts.a
        ..lastAcceptedAt = accounts.now
        ..newSessions = [accounts.a.sessionAt(next, id: 'session-new')]
        ..deliver();
      await tester.pumpAndSettle();
      await start(tester);
      expect(accounts.phone.visible, isEmpty);
      expect(count('Missed session'), 1);
      expect(count('Overdue'), 1);
      expect(idOf('Missed session'), isNot(missed));
      expect(
        accounts.phone.alarms[idOf('Missed session')]!.at,
        next.add(const Duration(minutes: 45)),
      );
    });

    testWidgets('logout and a switch leave none of A, and its tap leads '
        'nowhere for B', (tester) async {
      await start(tester);
      final phone = accounts.phone;
      phone.deliver(idOf('Missed session'));
      final shown = phone.visible.values.single;
      expect(shown.payload, contains('uid-a'));
      await accounts.signOut();
      await tester.pumpAndSettle();
      expect(onPhone(), isEmpty);
      await accounts.signIn(accounts.b);
      await tester.pumpAndSettle();
      expect(onPhone(), contains('Missed session'));
      expect(onPhone(), contains('Overdue'));
      expect(onPhone(), isNot(contains('uid-a')));
      // Android passed the tap on just before the clean-up.
      phone.visible[1] = shown;
      phone.tap(1);
      await tester.pumpAndSettle();
      expect(tab(tester), ShellTab.home);
    });

    testWidgets('one that was shown or tapped does not come again', (
      tester,
    ) async {
      await start(tester);
      final phone = accounts.phone;
      final id = idOf('Missed session');
      accounts.now = isolationNow.add(const Duration(hours: 1));
      phone.deliver(id);
      resume(tester);
      await tester.pumpAndSettle();
      expect(phone.visible, contains(id), reason: 'still missed');
      phone.tap(id);
      resume(tester);
      await tester.pumpAndSettle();
      await start(tester); // A new run of the app.
      expect(onPhone(), isNot(contains('Missed session')));
    });

    testWidgets('a tap opens the Planner or the tasks', (tester) async {
      await start(tester);
      final phone = accounts.phone;
      for (final (title, expected) in [
        ('Missed session', ShellTab.planner),
        ('Overdue', ShellTab.tasks),
        // Every other reminder only opens the app.
        ('Lecture', ShellTab.tasks),
      ]) {
        final id = idOf(title);
        phone
          ..deliver(id)
          ..tap(id);
        await tester.pumpAndSettle();
        expect(tab(tester), expected, reason: title);
      }
      // The Planner may offer a plan. Nothing is stored without the student.
      expect(accounts.a.writes, 0);
    });

    testWidgets('each of several shown together works by itself', (
      tester,
    ) async {
      await start(tester);
      final phone = accounts.phone;
      final ids = [
        for (final title in ['Missed session', 'Overdue', 'Lecture'])
          idOf(title),
      ];
      ids.forEach(phone.deliver);
      // A tap on the closed group of them only opens the app.
      resume(tester);
      await tester.pumpAndSettle();
      expect(tab(tester), ShellTab.home);
      expect(phone.visible.keys, unorderedEquals(ids));
      phone.tap(ids[1]);
      await tester.pumpAndSettle();
      expect(tab(tester), ShellTab.tasks);
      expect(phone.visible.keys, unorderedEquals([ids[0], ids[2]]));
      phone.tap(ids[0]);
      await tester.pumpAndSettle();
      expect(tab(tester), ShellTab.planner);
      expect(phone.visible.keys, [ids[2]]);
      await accounts.signOut();
      await tester.pumpAndSettle();
      expect(onPhone(), isEmpty);
    });

    testWidgets('of two quick taps both alerts go and the last one leads', (
      tester,
    ) async {
      await start(tester);
      final phone = accounts.phone;
      final ids = [idOf('Overdue'), idOf('Missed session')];
      ids.forEach(phone.deliver);
      ids.forEach(phone.tap);
      await tester.pumpAndSettle();
      expect(tab(tester), ShellTab.planner);
      expect(phone.visible, isEmpty);
    });

    testWidgets('a tap with the app in the background opens the tab', (
      tester,
    ) async {
      await start(tester);
      final id = idOf('Overdue');
      accounts.phone.deliver(id);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      accounts.phone.tap(id);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(tab(tester), ShellTab.tasks);
    });

    testWidgets('a tap that starts the app waits for the sign-in', (
      tester,
    ) async {
      await start(tester);
      final id = idOf('Missed session');
      final shown = accounts.phone.alarms[id]!;
      for (final (signedIn, expected) in [
        (accountA, ShellTab.planner),
        // B never follows a notification of A.
        (accountB, ShellTab.home),
      ]) {
        accounts = TwoAccounts(signedIn: signedIn);
        accounts.phone
          ..visible[id] = shown
          ..launchPayload = shown.payload;
        await start(tester);
        expect(accounts.phone.visible, isEmpty);
        expect(find.byType(AppShell), findsOneWidget);
        expect(tab(tester), expected, reason: signedIn.uid);
      }
    });

    testWidgets('a tap is forgotten when nobody is signed in', (tester) async {
      await start(tester);
      final payload = accounts.phone.alarms[idOf('Missed session')]!.payload;
      accounts = TwoAccounts();
      accounts.phone.launchPayload = payload;
      await start(tester);
      await accounts.signIn(accounts.a);
      await tester.pumpAndSettle();
      expect(tab(tester), ShellTab.home);
    });

    testWidgets('a tap closes no open screen', (tester) async {
      await start(tester);
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .push(
            MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
          );
      await tester.pumpAndSettle();
      final id = idOf('Missed session');
      accounts.phone
        ..deliver(id)
        ..tap(id);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(tab(tester), ShellTab.planner);
    });
  });

  testWidgets('a refused permission blocks nothing and is asked for once', (
    tester,
  ) async {
    accounts.phone
      ..allowed = false
      ..grants = false;
    await start(tester);
    accounts.a.deliver();
    resume(tester);
    await tester.pumpAndSettle();
    expect(accounts.phone.requests, 1);
    expect(find.byType(AppShell), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Ready for when the student allows them in the phone's settings.
    expect(onPhone(), contains('Hall A'));
  });

  testWidgets('the permission is not asked for without a reminder', (
    tester,
  ) async {
    accounts = TwoAccounts();
    await start(tester);
    expect(accounts.phone.requests, 0);
  });
}
