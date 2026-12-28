// SFP-27 (SF-023): the stored theme and settings, per account, with the real
// app and repositories against the local Firebase Emulator Suite. Synthetic
// accounts only; never runs against the cloud.
//
// Run with Auth + Firestore emulators and an Android emulator connected:
//   flutter test integration_test/settings_emulator_test.dart

library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firebase_environment.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/calendar/presentation/screens/study_availability_screen.dart';
import 'package:studyflow/features/planner/data/firebase_planner_repository.dart';
import 'package:studyflow/features/planner/domain/planner_repository.dart';
import 'package:studyflow/features/settings/data/firebase_settings_repository.dart';
import 'package:studyflow/features/settings/presentation/screens/settings_screen.dart';
import 'package:studyflow/features/settings/providers/settings_providers.dart';
import 'package:studyflow/features/settings/providers/theme_providers.dart';
import 'package:studyflow/models/models.dart';

import '../test/notifications/fake_local_notifications.dart';

const _password = 'Password1';
final _stamp = DateTime.utc(2026, 12, 14, 9);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final run = DateTime.now().microsecondsSinceEpoch;
  var students = 0;
  late FirebaseEnvironment environment;
  late FirebaseFirestore db;
  late FirebaseAuthRepository auth;

  setUpAll(() async {
    TimeZoneBootstrap.initialize();
    environment = await FirebaseBootstrap.initialize();
    expect(environment.usesEmulator, isTrue, reason: 'must never hit cloud');
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
  });
  setUp(() => auth.logout());
  tearDown(() => auth.logout());

  /// Registers a student whose setup is done, and leaves them signed in.
  Future<({String uid, String email})> register() async {
    final email = 'sfp27-$run-${students++}@example.test';
    final user = await auth.register(
      fullName: 'Student $students',
      email: email,
      password: _password,
    );
    await db.doc('users/${user.uid}').update({'onboardingCompleted': true});
    return (uid: user.uid, email: email);
  }

  FirebaseSettingsRepository repository(String uid) =>
      FirebaseSettingsRepository(
        firestore: db,
        uid: uid,
        clock: FixedClock(_stamp),
      );
  const server = GetOptions(source: Source.server);
  Future<Map<String, dynamic>> stored(String uid) async =>
      (await db.doc('users/$uid/settings/main').get(server)).data()!;
  Future<int> revision(String uid) async =>
      (await db.doc('users/$uid/plannerState/current').get(server))
              .data()!['inputRevision']
          as int;

  group('editSettings', () {
    test('changes one field, keeps the rest and its planning rule', () async {
      final student = await register();
      final repo = repository(student.uid);
      await repo.editSettings(
        (s) => s.copyWith(
          breakMinutes: 20,
          notifications: s.notifications.withType(
            NotificationType.exam,
            enabled: false,
          ),
        ),
      );
      expect(await revision(student.uid), 1, reason: 'a break is planning');
      final before = await stored(student.uid);

      await repo.editSettings((s) => s.copyWith(theme: ThemePreference.dark));
      expect(await stored(student.uid), {...before, 'theme': 'dark'});
      expect(await revision(student.uid), 1, reason: 'a theme is not');

      await repo.editSettings(
        (s) => s.copyWith(
          notifications: s.notifications.withType(
            NotificationType.exam,
            enabled: true,
          ),
        ),
      );
      expect(await revision(student.uid), 1, reason: 'nor is a reminder');

      final all = await db
          .collection('users/${student.uid}/settings')
          .get(server);
      expect(all.docs.map((doc) => doc.id), ['main']);
    });

    test('simultaneous edits of different fields are all kept', () async {
      final student = await register();
      final repo = repository(student.uid);
      await Future.wait([
        repo.editSettings((s) => s.copyWith(theme: ThemePreference.dark)),
        repo.editSettings((s) => s.copyWith(sessionMinutes: 25)),
        repo.editSettings((s) => s.copyWith(dailyLimitMinutes: 120)),
      ]);
      final saved = await stored(student.uid);
      expect(saved['theme'], 'dark');
      expect(saved['sessionMinutes'], 25);
      expect(saved['dailyLimitMinutes'], 120);
      expect(await revision(student.uid), 2);
    });

    test('one save of several planning fields is one revision', () async {
      final student = await register();
      final repo = repository(student.uid);
      UserSettings change(UserSettings s) => s.copyWith(
        sessionMinutes: 25,
        breakMinutes: 5,
        dailyLimitMinutes: 120,
      );
      await repo.editSettings(change);
      expect(await revision(student.uid), 1);
      final saved = await stored(student.uid);
      await repo.editSettings(change);
      expect(await stored(student.uid), saved);
      expect(await revision(student.uid), 1, reason: 'nothing changed');
    });

    test('competing edits of one field: each real change counts', () async {
      final student = await register();
      final repo = repository(student.uid);
      await repo.editSettings((s) => s.copyWith(breakMinutes: 20));
      await Future.wait([
        repo.editSettings((s) => s.copyWith(sessionMinutes: 25)),
        repo.editSettings((s) => s.copyWith(sessionMinutes: 45)),
      ]);
      final saved = await stored(student.uid);
      expect(saved['sessionMinutes'], anyOf(25, 45));
      expect(saved['breakMinutes'], 20);
      expect(await revision(student.uid), 3);
    });

    test('a new break makes a plan proposal stale, a theme does not', () async {
      final student = await register();
      final repo = repository(student.uid);
      final planner = FirebasePlannerRepository(
        firestore: db,
        uid: student.uid,
        clock: FixedClock(_stamp),
      );
      final kept = await planner.generateProposal();
      await repo.editSettings((s) => s.copyWith(theme: ThemePreference.dark));
      await planner.acceptPlan(kept);

      final stale = await planner.generateProposal();
      await repo.editSettings((s) => s.copyWith(breakMinutes: 20));
      await expectLater(
        planner.acceptPlan(stale),
        throwsA(isA<StaleProposalException>()),
      );
    });

    test('a missing document starts from the defaults', () async {
      final student = await register();
      await db.doc('users/${student.uid}/settings/main').delete();
      final repo = repository(student.uid);
      await repo.editSettings((s) => s.copyWith(theme: ThemePreference.light));
      final saved = await stored(student.uid);
      expect(saved['theme'], 'light');
      expect(saved['sessionMinutes'], UserSettings.defaultSessionMinutes);
      expect(await revision(student.uid), 0);
    });

    test('a rejected edit writes neither settings nor revision', () async {
      final student = await register();
      final before = await stored(student.uid);
      await expectLater(
        repository(student.uid)
            .editSettings((s) => s.copyWith(sessionMinutes: 0)),
        throwsA(isA<Object>()),
      );
      expect(await stored(student.uid), before);
      expect(await revision(student.uid), 0);
    });

    test('another student can neither read nor edit them', () async {
      final a = await register();
      await auth.logout();
      await register();
      final denied = throwsA(
        isA<FirebaseException>().having(
          (e) => e.code,
          'code',
          'permission-denied',
        ),
      );
      await expectLater(stored(a.uid), denied);
      await expectLater(
        repository(a.uid)
            .editSettings((s) => s.copyWith(theme: ThemePreference.dark)),
        denied,
      );
    });
  });

  testWidgets('A keeps Dark and B keeps Light across restarts and switches', (
    tester,
  ) async {
    final a = await register();
    await auth.logout();
    final b = await register();
    await auth.logout();

    final app = _App(tester, environment);
    await app.launch();
    expect(app.mode, ThemeMode.system);

    await app.login(a.email);
    await app.openSettings();
    await app.choose(ThemePreference.dark, () => stored(a.uid));
    expect(app.brightness, Brightness.dark);
    expect(await revision(a.uid), 0);

    // A new provider container and widget tree, as after a process restart.
    await app.launch();
    await app.waitUntil(() => app.mode == ThemeMode.dark, 'A after restart');
    await app.openSettings();
    await app.logout();

    app.modes.clear();
    await app.login(b.email);
    await app.openSettings();
    await app.choose(ThemePreference.light, () => stored(b.uid));
    expect(app.modes, isNot(contains(ThemeMode.dark)), reason: 'B saw A');
    expect((await stored(b.uid))['theme'], 'light');

    // Study preferences: one save, one revision, the theme stays.
    await app.tap('studyPreferences');
    await app.tap('sessionChip-25');
    await app.tap('limitChip-120');
    await app.tap('savePreferences');
    await app.waitFor(find.text('25 min sessions · 10 min breaks · 2 h/day'));
    expect(await revision(b.uid), 1);
    expect((await stored(b.uid))['theme'], 'light');

    await app.tap('studyAvailability');
    await app.waitFor(find.byType(StudyAvailabilityScreen));
    await tester.pumpAndSettle(); // Both pages have a back button until then.
    await tester.pageBack();
    await app.waitFor(find.byKey(const Key('settingsLogout')));
    await app.logout();

    app.modes.clear();
    await app.login(a.email);
    await app.waitUntil(() => app.mode == ThemeMode.dark, 'A again');
    expect(app.modes, isNot(contains(ThemeMode.light)), reason: 'A saw B');

    // System follows the phone.
    await app.openSettings();
    await app.choose(ThemePreference.system, () => stored(a.uid));
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    for (final brightness in Brightness.values) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpAndSettle();
      expect(app.brightness, brightness);
    }
    await app.logout();
    expect(tester.takeException(), isNull);
  });
}

class _App {
  _App(this.tester, this.environment);

  final WidgetTester tester;
  final FirebaseEnvironment environment;

  /// Every theme mode the app applied since the last clear.
  final modes = <ThemeMode>[];

  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(StudyFlowApp)));
  ThemeMode get mode => container.read(themeModeProvider);
  Brightness get brightness =>
      Theme.of(tester.element(find.byType(SettingsScreen))).brightness;

  Future<void> launch() async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          firebaseEnvironmentProvider.overrideWithValue(environment),
          localNotificationsProvider.overrideWithValue(
            FakeLocalNotifications(),
          ),
        ],
        child: const StudyFlowApp(),
      ),
    );
    container.listen(themeModeProvider, (_, next) => modes.add(next));
  }

  Future<void> login(String email) async {
    await waitFor(find.byKey(const Key('loginEmail')));
    await tester.enterText(find.byKey(const Key('loginEmail')), email);
    await tester.enterText(find.byKey(const Key('loginPassword')), _password);
    await tap('loginSubmit');
    await waitFor(find.byType(NavigationBar));
  }

  Future<void> openSettings() async {
    await tap('profileButton');
    await tap('openSettings');
    await waitFor(find.byKey(const Key('theme-dark')));
    await tester.pumpAndSettle();
  }

  /// Taps [theme] and waits until the server has it.
  Future<void> choose(
    ThemePreference theme,
    Future<Map<String, dynamic>> Function() stored,
  ) async {
    await tap('theme-${theme.name}');
    await waitUntil(
      () =>
          container.read(themeControllerProvider) == const ThemeChange() &&
          container.read(userSettingsProvider).value?.theme == theme,
      '$theme saved',
    );
    expect((await stored())['theme'], theme.name);
    await tester.pumpAndSettle();
  }

  Future<void> logout() async {
    await tap('settingsLogout');
    await waitFor(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await waitFor(find.byKey(const Key('loginEmail')));
    // Long enough for the server to reject a listener that is still open.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(mode, ThemeMode.system);
    expect(find.byType(SettingsScreen), findsNothing);
  }

  Future<void> tap(String key) async {
    final finder = find.byKey(Key(key)).hitTestable(at: Alignment.center);
    await waitFor(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(Key(key)).last);
    await tester.pumpAndSettle();
    await tester.tap(finder.last);
    await tester.pump();
  }

  Future<void> waitFor(Finder finder) =>
      waitUntil(() => finder.evaluate().isNotEmpty, '$finder');

  Future<void> waitUntil(ValueGetter<bool> done, String what) async {
    for (var i = 0; i < 200; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (done()) return;
    }
    fail('Timed out waiting for $what');
  }
}
