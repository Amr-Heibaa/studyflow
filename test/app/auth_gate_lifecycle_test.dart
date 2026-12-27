// SF-034 (SFP-38): the gate must not take a student's screens away while their
// profile is read again. No Firebase.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/app/auth_gate.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/onboarding/presentation/screens/first_time_setup_screen.dart';
import 'package:studyflow/features/planner/providers/planner_providers.dart';
import 'package:studyflow/features/profile/data/student_repository.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/models/student_profile.dart';

import '../account_isolation/account_fixtures.dart';
import '../auth/fake_auth_repository.dart';
import '../widgets/test_harness.dart';

const _student = AuthUser(uid: 'uid-s', email: 'student@example.test');

/// Answers the first read at once. Later reads wait for [answer].
final class _SlowRereads implements StudentRepository {
  _SlowRereads({required this.setupDone});

  final bool setupDone;
  int reads = 0;
  MultiStreamController<StudentProfile?>? _open;

  StudentProfile get profile => StudentProfile(
    uid: _student.uid,
    fullName: 'Test Student',
    email: _student.email,
    timeZone: 'Africa/Cairo',
    onboardingCompleted: setupDone,
    createdAt: DateTime.utc(2026, 12, 10),
    updatedAt: DateTime.utc(2026, 12, 10),
  );

  void answer() => _open!.add(profile);
  void fail() => _open!.addError(const FormatException('bad profile'));

  @override
  Stream<StudentProfile?> watchProfile() => Stream.multi((controller) {
    _open = controller;
    if (reads++ == 0) controller.add(profile);
  });

  @override
  Future<void> updateProfile(StudentProfile profile) async {}
}

Future<void> _pump(WidgetTester tester, _SlowRereads repository) =>
    pumpStudyFlowApp(
      tester,
      auth: FakeAuthRepository(signedIn: _student),
      profiles: {_student.uid: repository},
    );

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  testWidgets('a new account\'s plan is not read before its documents exist', (
    tester,
  ) async {
    final setup = Completer<void>();
    final accounts = TwoAccounts(signedIn: accountA)
      ..auth.setupGate = setup
      // Firestore has no planner state yet; its read ends in a final error.
      ..a.plannerStateMode = ReadMode.failing;
    await tester.pumpWidget(
      ProviderScope(overrides: accounts.overrides, child: const StudyFlowApp()),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SplashScreen), findsOneWidget);

    accounts.a.plannerStateMode = ReadMode.data;
    setup.complete();
    await tester.pumpAndSettle();

    expect(find.byType(AppShell), findsOneWidget);
    expect(find.text('Could not load your plan.'), findsNothing);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppShell)),
    );
    expect(container.read(plannerStateProvider).hasValue, isTrue);
  });

  testWidgets('a failed account setup still sets the stored reminders', (
    tester,
  ) async {
    // Like a start without a connection: the setup fails, the cache answers.
    final accounts = TwoAccounts(signedIn: accountA)..auth.failSetupTimes = 1;
    await tester.pumpWidget(
      ProviderScope(overrides: accounts.overrides, child: const StudyFlowApp()),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AccountSetupErrorScreen), findsOneWidget);
    expect(accounts.phone.alarms, isNotEmpty);
  });

  testWidgets('a repeated setup of a new account reads the plan again', (
    tester,
  ) async {
    final accounts = TwoAccounts(signedIn: accountA)
      ..auth.failSetupTimes = 1
      ..a.plannerStateMode = ReadMode.failing;
    await tester.pumpWidget(
      ProviderScope(overrides: accounts.overrides, child: const StudyFlowApp()),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AccountSetupErrorScreen), findsOneWidget);

    accounts.a.plannerStateMode = ReadMode.data;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.text('Could not load your plan.'), findsNothing);
  });

  testWidgets('a profile retry keeps the open tab shell', (tester) async {
    final repository = _SlowRereads(setupDone: true);
    await _pump(tester, repository);
    await tester.tap(find.byIcon(Icons.checklist_outlined));
    await tester.pump(const Duration(milliseconds: 500));
    final shell = tester.element(find.byType(AppShell));

    // What every Retry button on Home, Planner and Statistics does.
    ProviderScope.containerOf(shell).invalidate(studentProfileOf);
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.reads, 2);
    expect(find.byType(SplashScreen), findsNothing);
    expect(tester.element(find.byType(AppShell)), same(shell));

    repository.answer();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.element(find.byType(AppShell)), same(shell));
  });

  testWidgets('a profile that stops loading keeps the open tab shell', (
    tester,
  ) async {
    final repository = _SlowRereads(setupDone: true);
    await _pump(tester, repository);
    final shell = tester.element(find.byType(AppShell));

    repository.fail(); // Riverpod now waits before it reads again.
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(SplashScreen), findsNothing);
    expect(tester.element(find.byType(AppShell)), same(shell));
    await tester.pump(const Duration(seconds: 1)); // The new read starts.
    repository.answer();
    await tester.pump(const Duration(milliseconds: 100));
    expect(repository.reads, 2);
    expect(tester.element(find.byType(AppShell)), same(shell));
  });

  testWidgets('a profile retry keeps what was typed in first-time setup', (
    tester,
  ) async {
    final repository = _SlowRereads(setupDone: false);
    await _pump(tester, repository);
    await tester.enterText(
      find.byKey(const Key('setupUniversity')),
      'Synthetic University',
    );
    ProviderScope.containerOf(tester.element(find.byType(FirstTimeSetupScreen)))
        .invalidate(studentProfileOf);
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.reads, 2);
    expect(find.text('Synthetic University'), findsOneWidget);
    repository.answer();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Synthetic University'), findsOneWidget);
  });
}
