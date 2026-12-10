import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/app/auth_gate.dart';
import 'package:studyflow/app/shell_destinations.dart';
import 'package:studyflow/features/auth/presentation/screens/auth_flow_screen.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/profile/presentation/screens/profile_screen.dart';

import '../widgets/test_harness.dart';
import 'fake_auth_repository.dart';

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(Key(key)), text);
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _login(WidgetTester tester, String email, String password) async {
  await _enter(tester, 'loginEmail', email);
  await _enter(tester, 'loginPassword', password);
  await _tap(tester, 'loginSubmit');
}

Future<void> _register(
  WidgetTester tester, {
  String name = 'Alex Rivera',
  required String email,
  String password = 'Password1',
  String? confirm,
}) async {
  await _tap(tester, 'goToRegister');
  await _enter(tester, 'registerName', name);
  await _enter(tester, 'registerEmail', email);
  await _enter(tester, 'registerPassword', password);
  await _enter(tester, 'registerConfirm', confirm ?? password);
  await _tap(tester, 'registerSubmit');
}

/// Log out is on Profile (S24, SF-010), opened from the app-bar avatar.
Future<void> _openLogout(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('profileButton')).hitTestable());
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const Key('profileLogout')));
  await tester.tap(find.byKey(const Key('profileLogout')));
  await tester.pumpAndSettle();
}

Future<void> _logout(WidgetTester tester) async {
  await _openLogout(tester);
  await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
  await tester.pumpAndSettle();
}

String? _error(WidgetTester tester) {
  final finder = find.byKey(const Key('authError'));
  return finder.evaluate().isEmpty ? null : tester.widget<Text>(finder).data;
}

void main() {
  late FakeAuthRepository auth;

  setUp(() => auth = FakeAuthRepository());

  group('validation', () {
    testWidgets('login shows field errors and does not call the repository', (
      tester,
    ) async {
      await pumpStudyFlowApp(tester, auth: auth);
      await _tap(tester, 'loginSubmit');
      expect(find.text('Enter your email.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);

      await _login(tester, 'not-an-email', 'x');
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.byType(AppShell), findsNothing);
    });

    testWidgets('register enforces name, policy and matching confirmation', (
      tester,
    ) async {
      await pumpStudyFlowApp(tester, auth: auth);
      await _register(
        tester,
        name: ' ',
        email: 'alex@uni.edu',
        password: 'password',
        confirm: 'different',
      );
      expect(find.text('Enter your full name.'), findsOneWidget);
      expect(find.text('Add at least one number.'), findsOneWidget);
      expect(find.text('Passwords do not match.'), findsOneWidget);
      expect(auth.current, isNull);
    });
  });

  group('registration', () {
    testWidgets('creates the account once and opens the shell', (tester) async {
      await pumpStudyFlowApp(tester, auth: auth);
      await _register(tester, email: 'alex@uni.edu');

      expect(find.byType(AppShell), findsOneWidget);
      expect(auth.current?.email, 'alex@uni.edu');
      // Register + the gate's setup both ran; documents created once.
      expect(auth.initialized, {auth.current!.uid: 1});
    });

    testWidgets('duplicate email shows a safe error and stays signed out', (
      tester,
    ) async {
      auth.addAccount('taken@uni.edu', 'Password1', uid: 'existing');
      await pumpStudyFlowApp(tester, auth: auth);
      await _register(tester, email: 'taken@uni.edu');

      expect(
        _error(tester),
        'An account with this email already exists. Log in instead.',
      );
      expect(find.byType(AppShell), findsNothing);
      expect(auth.current, isNull);
    });

    testWidgets('shows loading and blocks double submit while running', (
      tester,
    ) async {
      auth.gate = Completer<void>();
      await pumpStudyFlowApp(tester, auth: auth);
      await _tap(tester, 'goToRegister');
      await _enter(tester, 'registerName', 'Alex');
      await _enter(tester, 'registerEmail', 'alex@uni.edu');
      await _enter(tester, 'registerPassword', 'Password1');
      await _enter(tester, 'registerConfirm', 'Password1');
      await tester.tap(find.byKey(const Key('registerSubmit')));
      await tester.pump();

      expect(
        find.descendant(
          of: find.byKey(const Key('registerSubmit')),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      final button = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('registerSubmit')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(button.onPressed, isNull);

      auth.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AppShell), findsOneWidget);
    });

    testWidgets('failed account setup offers a retry that recovers', (
      tester,
    ) async {
      auth.failSetupTimes = 2; // register's own call + the gate's first call
      await pumpStudyFlowApp(tester, auth: auth);
      await _register(tester, email: 'alex@uni.edu');

      expect(find.byType(AccountSetupErrorScreen), findsOneWidget);
      expect(find.byType(AppShell), findsNothing);
      expect(auth.initialized, isEmpty);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(AppShell), findsOneWidget);
      expect(auth.initialized, {auth.current!.uid: 1});
    });
  });

  group('login and logout', () {
    setUp(() => auth.addAccount('a@uni.edu', 'Password1', uid: 'uid-a'));

    testWidgets('wrong password and unknown email give the same error', (
      tester,
    ) async {
      await pumpStudyFlowApp(tester, auth: auth);
      await _login(tester, 'a@uni.edu', 'Wrong1234');
      final wrongPassword = _error(tester);
      await _login(tester, 'nobody@uni.edu', 'Password1');
      expect(_error(tester), wrongPassword);
      expect(wrongPassword, 'Incorrect email or password.');
      expect(find.byType(AppShell), findsNothing);
    });

    testWidgets('valid login opens the shell; logout returns to login', (
      tester,
    ) async {
      await pumpStudyFlowApp(tester, auth: auth);
      await _login(tester, 'a@uni.edu', 'Password1');
      expect(find.byType(AppShell), findsOneWidget);

      await _logout(tester);
      expect(find.byType(AuthFlowScreen), findsOneWidget);
      expect(auth.current, isNull);
      expect(_error(tester), isNull);
    });

    testWidgets('logout can be cancelled', (tester) async {
      await pumpStudyFlowApp(tester, auth: auth);
      await _login(tester, 'a@uni.edu', 'Password1');
      await _openLogout(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.byType(AuthFlowScreen), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(AppShell), findsOneWidget);
    });
  });

  group('account switching', () {
    testWidgets('no user state or form input carries over to the next user', (
      tester,
    ) async {
      auth.addAccount('a@uni.edu', 'Password1', uid: 'uid-a');
      auth.addAccount('b@uni.edu', 'Password1', uid: 'uid-b');
      await pumpStudyFlowApp(tester, auth: auth);
      await _login(tester, 'a@uni.edu', 'Password1');

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      expect(container.read(currentUidProvider), 'uid-a');
      container.read(shellTabProvider.notifier).select(ShellTab.tasks);
      await tester.pumpAndSettle();

      await _logout(tester);
      expect(container.read(currentUidProvider), isNull);
      // The signed-out login form starts blank (A's email is not prefilled).
      expect(find.text('a@uni.edu'), findsNothing);

      await _login(tester, 'b@uni.edu', 'Password1');
      expect(find.byType(AppShell), findsOneWidget);
      expect(container.read(currentUidProvider), 'uid-b');
      expect(container.read(shellTabProvider), ShellTab.home);
      expect(container.read(authStatusProvider), AuthStatus.signedIn);
    });

    testWidgets('a previous login error is not shown to the next user', (
      tester,
    ) async {
      auth.addAccount('b@uni.edu', 'Password1', uid: 'uid-b');
      await pumpStudyFlowApp(tester, auth: auth);
      await _login(tester, 'b@uni.edu', 'nope');
      expect(_error(tester), isNotNull);
      await _login(tester, 'b@uni.edu', 'Password1');
      await _logout(tester);
      expect(_error(tester), isNull);
    });
  });
}
