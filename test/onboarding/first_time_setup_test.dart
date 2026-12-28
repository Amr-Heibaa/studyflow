// SF-010 (SFP-14): first-time setup (S04) and the gate's setup branch,
// driven by in-memory fakes. No Firebase.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/courses/data/course_repository.dart';
import 'package:studyflow/features/courses/data/course_repository_failure.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/onboarding/domain/setup_defaults.dart';
import 'package:studyflow/features/onboarding/presentation/screens/first_time_setup_screen.dart';
import 'package:studyflow/features/onboarding/providers/onboarding_providers.dart';
import 'package:studyflow/features/profile/data/student_repository.dart';
import 'package:studyflow/features/settings/data/settings_repository.dart';
import 'package:studyflow/features/settings/providers/settings_providers.dart';
import 'package:studyflow/models/models.dart';

import '../auth/fake_auth_repository.dart';
import '../models/calendar_fake_repositories.dart';
import '../models/fake_repositories.dart';
import '../widgets/test_harness.dart';

const _student = AuthUser(uid: 'uid-s', email: 'student@example.test');
final _now = DateTime(2026, 12, 10, 10);

/// Counts writes so tests can prove a step saved nothing.
final class _CountingSettings implements SettingsRepository {
  _CountingSettings(this._inner);

  final FakeSettingsRepository _inner;
  var updates = 0;

  UserSettings get value => _inner.value;
  int get inputRevision => _inner.inputRevision;

  @override
  Stream<UserSettings> watchSettings() => _inner.watchSettings();

  @override
  Future<void> updateSettings(UserSettings settings) {
    updates++;
    return _inner.updateSettings(settings);
  }

  @override
  Future<void> editSettings(
    UserSettings Function(UserSettings current) change,
  ) => updateSettings(change(value));
}

/// Fails the course adds listed in [failOn] (1-based call numbers).
final class _FlakyCourses implements CourseRepository {
  _FlakyCourses(this._inner, {required this.failOn});

  final FakeCourseRepository _inner;
  final Set<int> failOn;
  var _calls = 0;

  @override
  Stream<List<Course>> watchCourses({bool includeArchived = false}) =>
      _inner.watchCourses(includeArchived: includeArchived);

  @override
  Future<void> add(Course course) {
    _calls++;
    if (failOn.contains(_calls)) throw StateError('offline');
    return _inner.add(course);
  }

  @override
  Future<void> update(Course course) => _inner.update(course);

  @override
  Future<void> archive(String courseId) => _inner.archive(courseId);

  @override
  Future<void> restore(String courseId) => _inner.restore(courseId);
}

/// Stores the first add but reports it as failed (a lost reply); later adds
/// of an existing ID fail like the Firestore repository does.
final class _LostAckCourses implements CourseRepository {
  _LostAckCourses(this._inner);

  final FakeCourseRepository _inner;
  var _calls = 0;

  @override
  Stream<List<Course>> watchCourses({bool includeArchived = false}) =>
      _inner.watchCourses(includeArchived: includeArchived);

  @override
  Future<void> add(Course course) async {
    _calls++;
    if (_inner.values.any((c) => c.id == course.id)) {
      throw const CourseRepositoryFailure(CourseRepositoryError.alreadyExists);
    }
    await _inner.add(course);
    if (_calls == 1) throw StateError('connection lost');
  }

  @override
  Future<void> update(Course course) => _inner.update(course);

  @override
  Future<void> archive(String courseId) => _inner.archive(courseId);

  @override
  Future<void> restore(String courseId) => _inner.restore(courseId);
}

class _Env {
  _Env({UserSettings? settings, CourseRepository Function(_Env)? courses}) {
    this.settings = _CountingSettings(
      FakeSettingsRepository(now: () => _now, seed: settings),
    );
    courseRepo = courses?.call(this) ?? fakeCourses;
  }

  final profiles = <String, StudentRepository>{};
  final fakeCourses = FakeCourseRepository(now: () => _now);
  final availability = FakeAvailabilityRepository(now: () => _now);
  late final _CountingSettings settings;
  late final CourseRepository courseRepo;

  StudentProfile get profile =>
      (profiles[_student.uid]! as FakeStudentRepository).value!;
}

Future<void> _pump(
  WidgetTester tester,
  _Env env, {
  bool setupCompleted = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await pumpStudyFlowApp(
    tester,
    auth: FakeAuthRepository(signedIn: _student),
    setupCompleted: setupCompleted,
    profiles: env.profiles,
    overrides: [
      courseRepositoryProvider.overrideWithValue(env.courseRepo),
      availabilityRepositoryProvider.overrideWithValue(env.availability),
      settingsRepositoryProvider.overrideWithValue(env.settings),
      courseClockProvider.overrideWithValue(FixedClock(_now)),
      calendarClockProvider.overrideWithValue(FixedClock(_now)),
    ],
  );
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pump();
}

Future<void> _addCourse(WidgetTester tester, String name, String code) async {
  await _enter(tester, 'setupCourseName', name);
  await _enter(tester, 'setupCourseCode', code);
  await _tap(tester, 'setupAddCourse');
}

String? _setupError(WidgetTester tester) {
  final finder = find.byKey(const Key('setupError'));
  return finder.evaluate().isEmpty ? null : tester.widget<Text>(finder).data;
}

void main() {
  group('gate', () {
    testWidgets('a new student sees setup; skip opens the tabs and saves '
        'nothing else', (tester) async {
      final env = _Env();
      await _pump(tester, env);
      expect(find.byType(FirstTimeSetupScreen), findsOneWidget);
      expect(find.byType(AppShell), findsNothing);
      expect(find.text('Step 1 of 4'), findsOneWidget);

      await _tap(tester, 'skipSetup');
      expect(find.byType(AppShell), findsOneWidget);
      expect(find.textContaining('Setup skipped'), findsOneWidget);
      expect(env.profile.onboardingCompleted, isTrue);
      expect(env.profile.fullName, 'Test Student');
      expect(env.fakeCourses.values, isEmpty);
      expect(env.availability.inputRevision, 0);
      expect(env.settings.updates, 0);
    });

    testWidgets('a returning student is not sent through setup again', (
      tester,
    ) async {
      final env = _Env();
      await _pump(tester, env);
      await _tap(tester, 'skipSetup');

      // Next app start with the same stored profile.
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, env);
      expect(find.byType(FirstTimeSetupScreen), findsNothing);
      expect(find.byType(AppShell), findsOneWidget);
    });

    testWidgets('a student who already finished setup opens the tabs', (
      tester,
    ) async {
      await _pump(tester, _Env(), setupCompleted: true);
      expect(find.byType(AppShell), findsOneWidget);
      expect(find.byType(FirstTimeSetupScreen), findsNothing);
    });
  });

  group('steps', () {
    testWidgets('completing every step saves each one through the shared '
        'repositories', (tester) async {
      final env = _Env();
      await _pump(tester, env);

      // Step 1 — about you.
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('setupName')))
            .controller!
            .text,
        'Test Student',
      );
      await _enter(tester, 'setupName', '  ');
      await _tap(tester, 'setupNext');
      expect(find.text('Enter your full name.'), findsOneWidget);
      expect(find.text('Step 1 of 4'), findsOneWidget);

      await _enter(tester, 'setupName', 'Mona Adel');
      await _enter(tester, 'setupUniversity', '  MIU ');
      await _tap(tester, 'setupNext');
      expect(env.profile.fullName, 'Mona Adel');
      expect(env.profile.university, 'MIU');
      expect(env.profile.onboardingCompleted, isFalse);
      expect(find.text('Add your courses'), findsOneWidget);

      // Step 2 — courses (validated, removable until saved).
      expect(find.byKey(const Key('noSetupCourses')), findsOneWidget);
      await _tap(tester, 'setupAddCourse');
      expect(find.text('Enter the course name.'), findsOneWidget);
      expect(find.text('Enter the code.'), findsOneWidget);

      await _addCourse(tester, 'Mobile Programming', 'csc 42');
      expect(find.text('Use a format like CSC422.'), findsOneWidget);
      await _addCourse(tester, 'Mobile Programming', 'csc 422');
      expect(find.byKey(const Key('draftCourse-CSC422')), findsOneWidget);

      await _addCourse(tester, 'Algorithms', 'CSC422');
      expect(find.text('Already added.'), findsOneWidget);
      await _addCourse(tester, 'Algorithms', 'CSC301');
      await _tap(tester, 'removeCourse-CSC301');
      expect(find.byKey(const Key('draftCourse-CSC301')), findsNothing);
      await _addCourse(tester, 'Databases', 'CSC340');
      expect(env.fakeCourses.values, isEmpty, reason: 'saved on Continue');

      await _tap(tester, 'setupNext');
      final courses = env.fakeCourses.values;
      expect([for (final c in courses) c.code], ['CSC422', 'CSC340']);
      final mobile = courses.firstWhere((c) => c.code == 'CSC422');
      expect(mobile.name, 'Mobile Programming');
      expect(mobile.difficulty, CourseDifficulty.medium);
      expect(mobile.color, setupCourseColor(0));
      expect(mobile.isArchived, isFalse);
      expect(mobile.creditHours, isNull);
      expect(mobile.id, hasLength(20));
      expect(
        courses.firstWhere((c) => c.code == 'CSC340').color,
        setupCourseColor(1),
      );
      expect(find.text('When can you study?'), findsOneWidget);

      // Step 3 — weekly availability.
      expect(find.text('Not available'), findsNWidgets(7));
      await _tap(tester, 'setupDay-1');
      await _tap(tester, 'setupDay-6');
      expect(find.text('18:00–21:00'), findsOneWidget);
      expect(find.text('10:00–13:00'), findsOneWidget);
      expect(find.textContaining('Total: 6 h per week'), findsOneWidget);
      await _tap(tester, 'setupNext');
      expect(env.availability.weekly.slotsFor(1), [MinuteRange(1080, 1260)]);
      expect(env.availability.weekly.slotsFor(6), [MinuteRange(600, 780)]);
      expect(env.availability.weekly.slotsFor(2), isEmpty);
      expect(env.availability.inputRevision, 1);
      expect(find.text('Study preferences'), findsOneWidget);

      // Step 4 — preferences, then finish.
      final chip = tester.widget<ChoiceChip>(
        find.byKey(const Key('sessionChip-50')),
      );
      expect(chip.selected, isTrue, reason: 'stored default is shown');
      await _tap(tester, 'sessionChip-25');
      await _tap(tester, 'breakChip-15');
      await _tap(tester, 'limitChip-180');
      expect(find.text('Finish setup'), findsOneWidget);
      await _tap(tester, 'setupNext');

      expect(env.settings.value.sessionMinutes, 25);
      expect(env.settings.value.breakMinutes, 15);
      expect(env.settings.value.dailyLimitMinutes, 180);
      expect(env.settings.value.theme, ThemePreference.system);
      expect(env.settings.inputRevision, 1);
      expect(env.profile.onboardingCompleted, isTrue);
      expect(find.byType(AppShell), findsOneWidget);
      expect(find.textContaining('Setup saved'), findsOneWidget);
    });

    testWidgets('continuing without changes writes nothing but completion, '
        'and keeps stored preferences', (tester) async {
      final stored = UserSettings.defaults(updatedAt: _now.toUtc()).copyWith(
        theme: ThemePreference.dark,
        sessionMinutes: 70,
        breakMinutes: 0,
        dailyLimitMinutes: 400,
      );
      final env = _Env(settings: stored);
      await _pump(tester, env);

      await _tap(tester, 'setupNext'); // about you, unchanged
      await _tap(tester, 'setupNext'); // no courses
      await _tap(tester, 'setupNext'); // no days switched on
      // Stored values outside the chip lists are offered and selected.
      for (final key in ['sessionChip-70', 'breakChip-0', 'limitChip-400']) {
        expect(tester.widget<ChoiceChip>(find.byKey(Key(key))).selected, true);
      }
      await _tap(tester, 'setupNext'); // finish

      expect(find.byType(AppShell), findsOneWidget);
      expect(env.profile.onboardingCompleted, isTrue);
      expect(env.profile.fullName, 'Test Student');
      expect(env.settings.updates, 0);
      expect(env.settings.value.theme, ThemePreference.dark);
      expect(env.availability.inputRevision, 0);
      expect(env.fakeCourses.values, isEmpty);
    });

    testWidgets('Back keeps what was typed on every step', (tester) async {
      final env = _Env();
      await _pump(tester, env);
      await _enter(tester, 'setupName', 'Mona Adel');
      await _tap(tester, 'setupNext');
      await _addCourse(tester, 'Mobile Programming', 'CSC422');

      await _tap(tester, 'setupBack');
      expect(find.text('Step 1 of 4'), findsOneWidget);
      expect(find.text('Mona Adel'), findsOneWidget);
      await _tap(tester, 'setupNext');
      expect(find.byKey(const Key('draftCourse-CSC422')), findsOneWidget);
    });

    testWidgets('a failed course save keeps the unsaved courses for a retry '
        'and never adds one twice', (tester) async {
      final env = _Env(
        courses: (env) => _FlakyCourses(env.fakeCourses, failOn: {2}),
      );
      await _pump(tester, env);
      await _tap(tester, 'setupNext');
      await _addCourse(tester, 'Mobile Programming', 'CSC422');
      await _addCourse(tester, 'Databases', 'CSC340');

      await _tap(tester, 'setupNext');
      expect(_setupError(tester), setupErrorMessage);
      expect(find.text('Add your courses'), findsOneWidget);
      expect(find.byKey(const Key('savedCourse-CSC422')), findsOneWidget);
      expect(find.byKey(const Key('draftCourse-CSC340')), findsOneWidget);
      expect([for (final c in env.fakeCourses.values) c.code], ['CSC422']);

      await _tap(tester, 'setupNext');
      expect(_setupError(tester), isNull);
      expect(find.text('When can you study?'), findsOneWidget);
      expect(
        [for (final c in env.fakeCourses.values) c.code],
        ['CSC422', 'CSC340'],
      );
    });

    testWidgets('a retry after a save that was stored but reported as failed '
        'does not fail again or add the course twice', (tester) async {
      final env = _Env(courses: (env) => _LostAckCourses(env.fakeCourses));
      await _pump(tester, env);
      await _tap(tester, 'setupNext');
      await _addCourse(tester, 'Mobile Programming', 'CSC422');

      await _tap(tester, 'setupNext');
      expect(_setupError(tester), setupErrorMessage);
      expect([for (final c in env.fakeCourses.values) c.code], ['CSC422']);

      await _tap(tester, 'setupNext');
      expect(_setupError(tester), isNull);
      expect(find.text('When can you study?'), findsOneWidget);
      expect([for (final c in env.fakeCourses.values) c.code], ['CSC422']);
    });
  });
}
