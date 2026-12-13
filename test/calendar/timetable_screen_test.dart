// SF-014 (SFP-18): timetable list, Add/Edit class form (S14) and the
// timetable controller, driven by in-memory fakes. No Firebase.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/app_shell.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/calendar/data/class_repository.dart';
import 'package:studyflow/features/calendar/presentation/screens/class_form_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/timetable_screen.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/planner/presentation/planner_class_input.dart';
import 'package:studyflow/models/models.dart';

import '../auth/fake_auth_repository.dart';
import '../models/calendar_fake_repositories.dart';
import '../models/calendar_fixtures.dart';
import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';
import '../widgets/test_harness.dart';

final _now = DateTime(2026, 12, 10, 10);

Course _course(String id, String code, {bool archived = false}) => buildCourse(
  id: id,
  name: 'Course $code',
  isArchived: archived,
  archivedAt: archived ? updatedAt : null,
).copyWith(code: code, color: '#2A9D8F');

/// Mon 10:00–11:30 CSC422 lecture.
TimetableClass _mondayLecture() => buildTimetableClass(
  id: 'k1',
  startMinute: 600,
  endMinute: 690,
  location: 'Room 204',
).copyWith(courseId: 'c1');

/// Passes everything to [_inner] until [fail] is set, then writes throw.
final class _FailingClasses implements ClassRepository {
  _FailingClasses(this._inner);

  final FakeClassRepository _inner;
  var fail = false;

  @override
  Stream<List<TimetableClass>> watchClasses() => _inner.watchClasses();

  @override
  Future<void> add(TimetableClass c) =>
      fail ? Future.error(StateError('offline')) : _inner.add(c);

  @override
  Future<void> update(TimetableClass c) =>
      fail ? Future.error(StateError('offline')) : _inner.update(c);

  @override
  Future<void> delete(String id) =>
      fail ? Future.error(StateError('offline')) : _inner.delete(id);
}

class _Env {
  _Env({List<Course>? courses, List<TimetableClass> classes = const []})
    : courses = FakeCourseRepository(
        now: () => _now,
        seed: courses ?? [_course('c1', 'CSC422'), _course('c2', 'CSC340')],
      ),
      classes = FakeClassRepository(seed: classes) {
    failing = _FailingClasses(this.classes);
  }

  final FakeCourseRepository courses;
  final FakeClassRepository classes;
  late final _FailingClasses failing;

  List<Override> get overrides => [
    courseRepositoryProvider.overrideWithValue(courses),
    classRepositoryProvider.overrideWithValue(failing),
    calendarClockProvider.overrideWithValue(FixedClock(_now)),
  ];
}

Future<void> _pump(WidgetTester tester, _Env env) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: env.overrides,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const TimetableScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

bool _enabled(WidgetTester tester, String key) =>
    tester.widget<FilledButton>(find.byKey(Key(key))).onPressed != null;

void main() {
  group('timetable list', () {
    testWidgets('a new account shows the empty state', (tester) async {
      await _pump(tester, _Env());
      expect(find.text('No classes yet'), findsOneWidget);
    });

    testWidgets('classes are grouped by weekday; archived courses hidden', (
      tester,
    ) async {
      final env = _Env(
        courses: [
          _course('c1', 'CSC422'),
          _course('old', 'OLD100', archived: true),
        ],
        classes: [
          _mondayLecture(),
          buildTimetableClass(
            id: 'k2',
            dayOfWeek: DateTime.wednesday,
            startMinute: 540,
            endMinute: 600,
            location: null,
          ).copyWith(courseId: 'c1', type: TimetableClassType.lab),
          buildTimetableClass(id: 'k3').copyWith(courseId: 'old'),
        ],
      );
      await _pump(tester, env);

      expect(find.text('Monday'), findsOneWidget);
      expect(find.text('Wednesday'), findsOneWidget);
      expect(find.text('CSC422 · Lecture'), findsOneWidget);
      expect(find.text('10:00–11:30 · Room 204'), findsOneWidget);
      expect(find.text('CSC422 · Lab'), findsOneWidget);
      expect(find.byKey(const Key('class-k3')), findsNothing);
    });
  });

  group('add class', () {
    testWidgets('a weekly class is saved, listed and bumps the revision', (
      tester,
    ) async {
      final env = _Env();
      await _pump(tester, env);

      await _tap(tester, 'addClass');
      expect(find.text('Add academic class'), findsOneWidget);
      expect(find.byKey(const Key('deleteClass')), findsNothing);

      // Required fields are reported after a save attempt.
      await _tap(tester, 'saveClass');
      expect(find.text('Choose a course.'), findsOneWidget);
      expect(find.text('Choose a day.'), findsOneWidget);
      expect(env.classes.values, isEmpty);

      await _tap(tester, 'classCourse-c2');
      await tester.tap(find.text('Tutorial'));
      await tester.pumpAndSettle();
      await _tap(tester, 'classDay-3');
      expect(find.textContaining('Repeats every Wednesday'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('classLocation')),
        '  Lab 3  ',
      );
      await _tap(tester, 'saveClass');

      final saved = env.classes.values.single;
      expect(saved.courseId, 'c2');
      expect(saved.type, TimetableClassType.tutorial);
      expect(saved.dayOfWeek, DateTime.wednesday);
      expect(saved.timeRange, MinuteRange(600, 690));
      expect(saved.location, 'Lab 3');
      expect(saved.id, hasLength(20));
      expect(env.classes.inputRevision, 1);

      expect(find.byType(ClassFormScreen), findsNothing);
      expect(
        find.text('CSC340 tutorial added · every Wednesday'),
        findsOneWidget,
      );
      expect(find.text('CSC340 · Tutorial'), findsOneWidget);
    });

    testWidgets('an empty location is stored as null', (tester) async {
      final env = _Env();
      await _pump(tester, env);
      await _tap(tester, 'addClass');
      await _tap(tester, 'classCourse-c1');
      await _tap(tester, 'classDay-5');
      await _tap(tester, 'saveClass');
      expect(env.classes.values.single.location, isNull);
    });

    testWidgets('an overlapping class is shown and cannot be saved', (
      tester,
    ) async {
      final env = _Env(classes: [_mondayLecture()]);
      await _pump(tester, env);
      await _tap(tester, 'addClass');
      await _tap(tester, 'classCourse-c2');
      await _tap(tester, 'classDay-1'); // default 10:00–11:30 overlaps

      expect(
        find.text(
          'Conflicts with CSC422 lecture (every Monday, 10:00–11:30). Pick '
          'another time or day.',
        ),
        findsOneWidget,
      );
      expect(_enabled(tester, 'saveClass'), isFalse);

      await _tap(tester, 'classDay-2');
      expect(find.byKey(const Key('classConflict')), findsNothing);
      expect(_enabled(tester, 'saveClass'), isTrue);
      await _tap(tester, 'saveClass');
      expect(env.classes.values, hasLength(2));
    });

    testWidgets('a class of an archived course does not block the slot', (
      tester,
    ) async {
      final env = _Env(
        courses: [
          _course('c2', 'CSC340'),
          _course('c1', 'CSC422', archived: true),
        ],
        classes: [_mondayLecture()],
      );
      await _pump(tester, env);
      await _tap(tester, 'addClass');
      await _tap(tester, 'classCourse-c2');
      await _tap(tester, 'classDay-1');
      expect(find.byKey(const Key('classConflict')), findsNothing);
      await _tap(tester, 'saveClass');
      expect(env.classes.values, hasLength(2));
    });

    testWidgets('without courses the form asks for a course first', (
      tester,
    ) async {
      await _pump(tester, _Env(courses: []));
      await _tap(tester, 'addClass');
      expect(find.byKey(const Key('classNoCourses')), findsOneWidget);
      expect(_enabled(tester, 'saveClass'), isFalse);
    });

    testWidgets('leaving with changes asks before discarding', (tester) async {
      final env = _Env();
      await _pump(tester, env);
      await _tap(tester, 'addClass');
      await _tap(tester, 'classCourse-c1');

      await _tap(tester, 'cancelClass');
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(find.byType(ClassFormScreen), findsOneWidget);

      await _tap(tester, 'cancelClass');
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(ClassFormScreen), findsNothing);
      expect(env.classes.values, isEmpty);
    });

    testWidgets('a failed save keeps the form open with a safe message', (
      tester,
    ) async {
      final env = _Env();
      await _pump(tester, env);
      await _tap(tester, 'addClass');
      await _tap(tester, 'classCourse-c1');
      await _tap(tester, 'classDay-4');
      env.failing.fail = true;
      await _tap(tester, 'saveClass');
      expect(find.byType(ClassFormScreen), findsOneWidget);
      expect(find.text(timetableErrorMessage), findsOneWidget);
    });
  });

  group('edit and delete', () {
    testWidgets('editing moves the class and keeps its ID and createdAt', (
      tester,
    ) async {
      final env = _Env(classes: [_mondayLecture()]);
      await _pump(tester, env);
      await _tap(tester, 'class-k1');
      expect(find.text('Edit academic class'), findsOneWidget);
      expect(
        find.text(
          'Repeats every Monday for the semester. Edits apply '
          'to every week.',
        ),
        findsOneWidget,
      );

      await _tap(tester, 'classDay-2');
      await tester.enterText(find.byKey(const Key('classLocation')), '');
      await _tap(tester, 'saveClass');

      final saved = env.classes.values.single;
      expect(saved.id, 'k1');
      expect(saved.dayOfWeek, DateTime.tuesday);
      expect(saved.location, isNull);
      expect(saved.createdAt, createdAt);
      expect(env.classes.inputRevision, 1);
      expect(find.text('Class updated'), findsOneWidget);
    });

    testWidgets('a class shorter than 30 minutes cannot be saved', (
      tester,
    ) async {
      final env = _Env(
        classes: [
          buildTimetableClass(
            id: 'short',
            startMinute: 600,
            endMinute: 620,
          ).copyWith(courseId: 'c1'),
        ],
      );
      await _pump(tester, env);
      await _tap(tester, 'class-short');
      expect(find.text('Classes must be at least 30 minutes.'), findsOneWidget);
      await _tap(tester, 'saveClass');
      expect(env.classes.inputRevision, 0);
      expect(find.byType(ClassFormScreen), findsOneWidget);
    });

    testWidgets('deleting asks first, then removes the class', (tester) async {
      final env = _Env(classes: [_mondayLecture()]);
      await _pump(tester, env);
      await _tap(tester, 'class-k1');

      await _tap(tester, 'deleteClass');
      expect(find.text('Delete this class?'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(env.classes.values, hasLength(1));

      await _tap(tester, 'deleteClass');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(env.classes.values, isEmpty);
      expect(env.classes.inputRevision, 1);
      expect(find.byType(ClassFormScreen), findsNothing);
      expect(find.text('Class deleted'), findsOneWidget);
      expect(find.text('No classes yet'), findsOneWidget);
    });
  });

  group('controller and planner input', () {
    test('save re-checks conflicts against the stored classes', () async {
      final env = _Env(classes: [_mondayLecture()]);
      final container = ProviderContainer(overrides: env.overrides);
      addTearDown(container.dispose);
      container.listen(timetableControllerProvider, (_, _) {});
      container.listen(timetableClassesProvider, (_, _) {});
      container.listen(activeCourseIdsProvider, (_, _) {});
      container.listen(coursesProvider, (_, _) {});
      await container.read(coursesProvider.future);

      final controller = container.read(timetableControllerProvider.notifier);
      final clash = buildTimetableClass(
        id: 'new',
        startMinute: 630,
        endMinute: 720,
      ).copyWith(courseId: 'c2');
      expect(
        await controller.save(clash, isNew: true),
        ClassSaveResult.conflict,
      );
      expect(controller.lastConflict?.id, 'k1');
      expect(env.classes.values, hasLength(1));
      expect(env.classes.inputRevision, 0);
    });

    test('planner slots follow every class change and skip archived '
        'courses', () async {
      final env = _Env(
        courses: [
          _course('c1', 'CSC422'),
          _course('old', 'OLD100', archived: true),
        ],
        classes: [
          _mondayLecture(),
          buildTimetableClass(id: 'gone').copyWith(courseId: 'old'),
        ],
      );
      final container = ProviderContainer(overrides: env.overrides);
      addTearDown(container.dispose);
      container.listen(plannerClassSlotsProvider, (_, _) {});
      await container.read(timetableClassesProvider.future);
      container.listen(coursesProvider, (_, _) {});
      await container.read(coursesProvider.future);

      List<String> ids() => [
        for (final s in container.read(plannerClassSlotsProvider).value!) s.id,
      ];
      expect(ids(), ['k1']);

      await env.classes.add(
        buildTimetableClass(
          id: 'k2',
          dayOfWeek: DateTime.friday,
        ).copyWith(courseId: 'c1'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(ids(), ['k1', 'k2']);

      await env.classes.delete('k1');
      await Future<void>.delayed(Duration.zero);
      expect(ids(), ['k2']);
    });
  });

  testWidgets('the Calendar tab opens the timetable', (tester) async {
    final env = _Env();
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await pumpStudyFlowApp(
      tester,
      auth: FakeAuthRepository(
        signedIn: const AuthUser(uid: 'uid-t', email: 't@example.test'),
      ),
      overrides: env.overrides,
    );
    expect(find.byType(AppShell), findsOneWidget);
    await tester.tap(find.text('Calendar').last);
    await tester.pumpAndSettle();
    await _tap(tester, 'calendarOpenTimetable');
    expect(find.byType(TimetableScreen), findsOneWidget);
  });
}
