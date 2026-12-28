// SFP-48: the real AuthGate and screens never show the previous student's
// data, in any frame of an account switch.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/presentation/screens/auth_flow_screen.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/presentation/screens/class_form_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/study_availability_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/timetable_screen.dart';
import 'package:studyflow/features/courses/presentation/screens/archived_courses_screen.dart';
import 'package:studyflow/features/courses/presentation/screens/courses_screen.dart';
import 'package:studyflow/features/courses/presentation/screens/course_details_screen.dart';
import 'package:studyflow/features/onboarding/presentation/screens/first_time_setup_screen.dart';
import 'package:studyflow/features/profile/presentation/screens/profile_screen.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/features/settings/presentation/screens/settings_screen.dart';
import 'package:studyflow/models/models.dart' show ThemePreference;

import 'account_fixtures.dart';

/// Text that only account A's data can produce: name, initials, email, zone,
/// class location, course, weekly slot, date change and daily limit.
final _onlyA = RegExp(
  r'Amina|^AA$|amina\.a@|Africa/Nairobi|Hall A|A course|\b0?8:00|\b10:00.*11:00'
  r'|2 h/day',
);

/// Whether the app already knows that A is no longer signed in.
bool _aIsGone(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(StudyFlowApp)))
        .read(currentUidProvider) !=
    accountA.uid;

List<String> _visibleA(WidgetTester tester) => [
  for (final element in find.byType(RichText).evaluate())
    if (_onlyA.hasMatch((element.widget as RichText).text.toPlainText()))
      (element.widget as RichText).text.toPlainText(),
  for (final element in find.byType(EditableText).evaluate())
    if (_onlyA.hasMatch((element.widget as EditableText).controller.text))
      'field: ${(element.widget as EditableText).controller.text}',
];

Future<TwoAccounts> _open(WidgetTester tester, {bool setupDone = true}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  final accounts = TwoAccounts(signedIn: accountA);
  accounts.a.setupDone = setupDone;
  await tester.pumpWidget(
    ProviderScope(overrides: accounts.overrides, child: const StudyFlowApp()),
  );
  await tester.pumpAndSettle();
  expect(
    find.byType(setupDone ? AppShell : FirstTimeSetupScreen),
    findsOneWidget,
  );
  return accounts;
}

/// Pumps [seconds] in small steps and returns every distinct text of A that
/// any frame showed.
Future<Set<String>> _watchFrames(WidgetTester tester, {int seconds = 2}) async {
  final shown = <String>{};
  for (var i = 0; i < seconds * 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (_aIsGone(tester)) shown.addAll(_visibleA(tester));
  }
  return shown;
}

/// Long enough for Riverpod's ten automatic retries (about 38 seconds).
const _retriesEnd = 45;

Future<void> _push(WidgetTester tester, Widget screen) async {
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

final _screens = <String, Widget Function()>{
  'Profile': ProfileScreen.new,
  'Timetable': TimetableScreen.new,
  'Study availability': StudyAvailabilityScreen.new,
  'Settings': SettingsScreen.new,
  'Course details': () => const CourseDetailsScreen(courseId: 'course-1'),
};

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  testWidgets('the screens show A while A is signed in', (tester) async {
    await _open(tester);
    expect(_visibleA(tester), isNotEmpty, reason: 'profile button initials');
    for (final MapEntry(key: name, value: screen) in _screens.entries) {
      await _push(tester, screen());
      expect(_visibleA(tester), isNotEmpty, reason: name);
    }
  });

  for (final viaSignOut in [true, false]) {
    final path = viaSignOut ? 'A, sign-out, B' : 'A directly to B';
    for (final MapEntry(key: name, value: screen) in _screens.entries) {
      testWidgets('$path, every B read fails: $name', (tester) async {
        final accounts = await _open(tester);
        // A opens the screen first, so its providers hold A's data.
        await _push(tester, screen());
        tester
            .state<NavigatorState>(find.byType(Navigator).first)
            .popUntil((route) => route.isFirst);
        await tester.pumpAndSettle();

        accounts.b.mode = ReadMode.failing;
        if (viaSignOut) {
          await accounts.signOut();
          await tester.pumpAndSettle();
        }
        await accounts.signIn(accounts.b);
        await tester.pump();
        final inShell = await _watchFrames(tester, seconds: _retriesEnd);
        expect(find.byType(AppShell), findsOneWidget);
        await _push(tester, screen());
        final onScreen = await _watchFrames(tester, seconds: _retriesEnd);
        expect(
          (inShell: inShell, onScreen: onScreen).toString(),
          '(inShell: {}, onScreen: {})',
        );
      });
    }

    testWidgets('$path, B loads', (tester) async {
      final accounts = await _open(tester);
      if (viaSignOut) {
        await accounts.signOut();
        await tester.pumpAndSettle();
      }
      await accounts.signIn(accounts.b);
      await tester.pump();
      expect(await _watchFrames(tester), isEmpty);
      expect(find.text('BB'), findsWidgets);
      await _push(tester, const ProfileScreen());
      expect(find.text('Basel Beta'), findsWidgets);
      expect(_visibleA(tester), isEmpty);
    });
  }

  // SFP-37: Home combines every read, so each one is B's or shows nothing.
  for (final viaSignOut in [true, false]) {
    for (final fails in [true, false]) {
      testWidgets('Home: ${viaSignOut ? 'A, sign-out, B' : 'A directly to B'}, '
          'B ${fails ? 'fails' : 'loads'}, then A again', (tester) async {
        final accounts = await _open(tester);
        accounts.a.classDay = accounts.b.classDay = isolationNow.weekday;
        accounts.a.deliver();
        await tester.pumpAndSettle();
        expect(find.text('Good afternoon, Amina'), findsOneWidget);
        expect(find.textContaining('Hall A'), findsOneWidget);

        if (fails) accounts.b.mode = ReadMode.failing;
        if (viaSignOut) {
          await accounts.signOut();
          await tester.pumpAndSettle();
        }
        await accounts.signIn(accounts.b);
        await tester.pump();
        expect(
          await _watchFrames(tester, seconds: fails ? _retriesEnd : 2),
          isEmpty,
        );
        expect(
          find.text('Good evening, Basel'),
          fails ? findsNothing : findsOneWidget,
        );
        expect(
          find.textContaining('Hall B'),
          fails ? findsNothing : findsOneWidget,
        );
        expect(
          find.text("Could not load today's classes."),
          fails ? findsOneWidget : findsNothing,
        );

        await accounts.signIn(accounts.a);
        await tester.pumpAndSettle();
        expect(find.text('Good afternoon, Amina'), findsOneWidget);
        expect(find.textContaining('Hall B'), findsNothing);
      });
    }
  }

  testWidgets('B\'s class form ignores A\'s classes when B\'s fail to load', (
    tester,
  ) async {
    final accounts = await _open(tester);
    // The same form does report the conflict to A.
    await _push(
      tester,
      ClassFormScreen(existing: accounts.a.timetableClass.copyWith(id: 'mine')),
    );
    expect(find.textContaining('Conflicts with'), findsOneWidget);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    accounts.b.classesMode = ReadMode.failing;
    await accounts.signOut();
    await tester.pumpAndSettle();
    await accounts.signIn(accounts.b);
    await _watchFrames(tester);
    // Same weekday and time as A's class, which B does not have.
    await _push(
      tester,
      ClassFormScreen(existing: accounts.a.timetableClass.copyWith(id: 'mine')),
    );
    await _watchFrames(tester, seconds: _retriesEnd);
    expect(find.textContaining('Conflicts with'), findsNothing);
  });

  testWidgets('B cannot add a task in A\'s time zone', (tester) async {
    final accounts = await _open(tester);
    accounts.b.mode = ReadMode.failing;
    await accounts.signOut();
    await tester.pumpAndSettle();
    await accounts.signIn(accounts.b);
    await _watchFrames(tester, seconds: _retriesEnd);
    await tester.tap(find.text('Tasks'));
    await tester.pump(const Duration(seconds: 1));
    final add = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.add),
        matching: find.byWidgetPredicate(
          (w) => w is IconButton && w.tooltip == 'Add task',
        ),
      ),
    );
    expect(add.onPressed, isNull, reason: 'B\'s time zone is unknown');
  });

  for (final (name, screen, error, content) in [
    (
      'Profile',
      ProfileScreen.new,
      'Could not load your profile',
      'Amina Alpha',
    ),
    (
      'Timetable',
      TimetableScreen.new,
      'Could not load your timetable',
      'Hall A',
    ),
    (
      'Study availability',
      StudyAvailabilityScreen.new,
      'Could not load your availability.',
      '10:00',
    ),
    ('Settings', SettingsScreen.new, 'Could not load your settings', '2 h/day'),
    ('Courses', CoursesScreen.new, null, 'A course'),
    ('Archived courses', ArchivedCoursesScreen.new, null, 'A course'),
    (
      'Course details',
      () => const CourseDetailsScreen(courseId: 'course-1'),
      'Could not load this course.',
      'A course',
    ),
  ]) {
    testWidgets('Retry reads the data again: $name', (tester) async {
      final accounts = await _open(tester);
      await accounts.signOut();
      await tester.pumpAndSettle();
      accounts.a.mode = ReadMode.failing;
      await accounts.signIn(accounts.a);
      await _watchFrames(tester, seconds: _retriesEnd);
      await _push(tester, screen());
      await _watchFrames(tester, seconds: _retriesEnd);
      if (error != null) expect(find.text(error), findsOneWidget);
      expect(find.textContaining(content), findsNothing);

      accounts.a.mode = ReadMode.data;
      await tester.tap(find.text('Try again').hitTestable());
      await tester.pumpAndSettle();
      expect(find.textContaining(content), findsWidgets);
    });
  }

  // The session can end without the Profile screen's log out: the account is
  // disabled or deleted, or its password changes on another device.
  testWidgets('a session that ends elsewhere closes an open form', (
    tester,
  ) async {
    final accounts = await _open(tester);
    await _push(tester, ClassFormScreen(existing: accounts.a.timetableClass));
    expect(_visibleA(tester), isNotEmpty);
    await accounts.signOut();
    await tester.pump();
    expect(await _watchFrames(tester), isEmpty);
    expect(find.byType(ClassFormScreen), findsNothing);
    expect(find.byType(AuthFlowScreen), findsOneWidget);
  });

  testWidgets('setup that finishes after the session ended stays silent', (
    tester,
  ) async {
    final accounts = await _open(tester, setupDone: false);
    final gate = accounts.a.writeGate = Completer<void>();
    await tester.tap(find.textContaining('Skip'));
    await tester.pump();
    expect(accounts.a.writes, 1);
    await accounts.signOut();
    await tester.pumpAndSettle();
    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AuthFlowScreen), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('auth and profile updates of one account keep the open form', (
    tester,
  ) async {
    final accounts = await _open(tester);
    await _push(tester, const ProfileScreen());
    await tester.ensureVisible(find.byKey(const Key('editProfile')));
    await tester.tap(find.byKey(const Key('editProfile')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('profileName')), 'Half typed');
    NavigatorState navigator() =>
        tester.state<NavigatorState>(find.byType(Navigator).first);
    final before = navigator();

    // Firebase reports the same account again, with other details.
    accounts.auth.addAccount(
      'amina.new@example.test',
      syntheticPassword,
      uid: accountA.uid,
    );
    await accounts.auth.login(
      email: 'amina.new@example.test',
      password: syntheticPassword,
    );
    await tester.pumpAndSettle();
    // The stored profile changes on another device.
    accounts.a.newName = 'Amina Renamed';
    accounts.a.deliver();
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(StudyFlowApp)),
    );
    expect(
      container.read(authStateProvider).value?.email,
      'amina.new@example.test',
    );
    expect(
      container.read(studentProfileProvider).value?.fullName,
      'Amina Renamed',
    );
    expect(navigator(), same(before));
    expect(find.text('Half typed'), findsOneWidget);
  });

  testWidgets('no frame shows A\'s dark theme once A is gone', (tester) async {
    final accounts = await _open(tester);
    accounts.a.theme = ThemePreference.dark;
    accounts.a.deliver();
    await _push(tester, const SettingsScreen());
    await tester.pumpAndSettle();
    Brightness brightness() =>
        Theme.of(tester.element(find.byType(Scaffold).first)).brightness;
    expect(brightness(), Brightness.dark);
    // An open sheet belongs to A as well.
    await tester.tap(find.byKey(const Key('studyPreferences')));
    await tester.pumpAndSettle();

    accounts.b.mode = ReadMode.failing;
    await accounts.signOut();
    for (final next in [null, accounts.b]) {
      if (next != null) await accounts.signIn(next);
      await tester.pump();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(_aIsGone(tester), isTrue);
        expect(brightness(), Brightness.light);
        expect(find.byType(SettingsScreen), findsNothing);
        expect(find.byType(BottomSheet), findsNothing);
      }
    }
    await _watchFrames(tester, seconds: _retriesEnd);
  });

  testWidgets('a settings update of one account keeps the open screen', (
    tester,
  ) async {
    final accounts = await _open(tester);
    await _push(tester, const SettingsScreen());
    final shell = tester.state(find.byType(AppShell, skipOffstage: false));
    accounts.a.theme = ThemePreference.dark;
    accounts.a.deliver();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(
      tester.state(find.byType(AppShell, skipOffstage: false)),
      same(shell),
    );
  });

  testWidgets('an open profile edit does not carry over to B', (tester) async {
    final accounts = await _open(tester);
    await _push(tester, const ProfileScreen());
    await tester.ensureVisible(find.byKey(const Key('editProfile')));
    await tester.tap(find.byKey(const Key('editProfile')));
    await tester.pumpAndSettle();
    await accounts.signIn(accounts.b);
    await tester.pump();
    expect(await _watchFrames(tester), isEmpty);
  });
}
