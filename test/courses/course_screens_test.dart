import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/courses/data/course_repository.dart';
import 'package:studyflow/features/courses/data/course_repository_failure.dart';
import 'package:studyflow/features/courses/domain/course_colors.dart';
import 'package:studyflow/features/courses/presentation/screens/courses_screen.dart';
import 'package:studyflow/features/courses/presentation/widgets/course_color_contrast.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';

void main() {
  final now = DateTime.utc(2026, 12, 10, 10);

  test('suggested course colours meet WCAG AA with their foreground', () {
    for (final option in courseColorOptions) {
      final background = courseColorFromHex(option.hex);
      final foreground = courseColorForeground(background);
      expect(
        _contrast(foreground, background),
        greaterThanOrEqualTo(4.5),
        reason: option.label,
      );
    }
  });

  testWidgets('small phone with 2x text has no overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repository = FakeCourseRepository(now: () => now);
    addTearDown(repository.close);

    await _pump(tester, repository);

    expect(tester.takeException(), isNull);
  });

  testWidgets('shows loading, empty and error states', (tester) async {
    await _pump(tester, const _StreamCourseRepository(Stream.empty()));
    expect(find.text('Loading courses…'), findsOneWidget);

    await _pump(tester, FakeCourseRepository(now: () => now));
    expect(find.text('No active courses'), findsOneWidget);
    expect(find.text('Archived courses'), findsOneWidget);

    await _pump(
      tester,
      _StreamCourseRepository(
        Stream.error(
          const CourseRepositoryFailure(CourseRepositoryError.unavailable),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('temporarily unavailable'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('validates the add form and creates a course', (tester) async {
    final repository = FakeCourseRepository(now: () => now);
    addTearDown(repository.close);
    await _pump(tester, repository);

    await tester.tap(find.byTooltip('Add course'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -1400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('courseSaveButton')));
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, 800));
    await tester.pumpAndSettle();
    expect(find.text('Course name is required.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('courseNameField')),
      'Algorithms',
    );
    await tester.enterText(
      find.byKey(const Key('courseCreditHoursField')),
      '3',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('courseSaveButton')));
    await tester.pumpAndSettle();

    expect(repository.values.single.name, 'Algorithms');
    expect(find.text('Algorithms'), findsOneWidget);
    expect(find.text('Course added.'), findsOneWidget);
  });

  testWidgets('add retry reuses the form course ID', (tester) async {
    final repository = _RecordingFailureCourseRepository();
    var sequence = 0;
    await _pump(tester, repository, idGenerator: () => 'id-${++sequence}');

    await tester.tap(find.byTooltip('Add course'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('courseNameField')),
      'Algorithms',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -1400));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('courseSaveButton')));
    await tester.pumpAndSettle();
    expect(find.textContaining('temporarily unavailable'), findsOneWidget);

    await tester.tap(find.byKey(const Key('courseSaveButton')));
    await tester.pumpAndSettle();

    expect(repository.addedIds, ['id-1', 'id-1']);
    expect(sequence, 1);
  });

  testWidgets('archive failure shows the repository reason', (tester) async {
    final repository = _FailingActionCourseRepository(
      now: now,
      seed: [buildCourse(name: 'Mobile Programming')],
      archiveFailure: const CourseRepositoryFailure(
        CourseRepositoryError.permissionDenied,
      ),
    );
    addTearDown(repository.close);
    await _pump(tester, repository);

    await tester.tap(find.byTooltip('Course actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Archive'));
    await tester.pumpAndSettle();

    expect(find.textContaining('do not have permission'), findsOneWidget);
    expect(repository.values.single.isArchived, isFalse);
  });

  testWidgets('update failure shows the repository reason', (tester) async {
    final repository = _FailingActionCourseRepository(
      now: now,
      seed: [buildCourse()],
      updateFailure: const CourseRepositoryFailure(
        CourseRepositoryError.permissionDenied,
      ),
    );
    addTearDown(repository.close);
    await _pump(tester, repository);

    await tester.tap(find.byTooltip('Course actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -1400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('courseSaveButton')));
    await tester.pumpAndSettle();

    expect(find.textContaining('do not have permission'), findsOneWidget);
  });

  testWidgets('restore failure shows the repository reason', (tester) async {
    final repository = _FailingActionCourseRepository(
      now: now,
      seed: [
        buildCourse(
          isArchived: true,
          archivedAt: now.subtract(const Duration(days: 1)),
        ),
      ],
      restoreFailure: const CourseRepositoryFailure(
        CourseRepositoryError.permissionDenied,
      ),
    );
    addTearDown(repository.close);
    await _pump(tester, repository);

    await tester.tap(find.text('Archived courses'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    expect(find.textContaining('do not have permission'), findsOneWidget);
    expect(repository.values.single.isArchived, isTrue);
  });

  testWidgets('long course names do not overflow active or archived cards', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repository = FakeCourseRepository(
      now: () => now,
      seed: [
        buildCourse(
          id: 'active',
          name: 'A very long active course name that must be truncated safely',
        ),
        buildCourse(
          id: 'archived',
          name:
              'A very long archived course name that must be truncated safely',
          isArchived: true,
          archivedAt: now,
        ),
      ],
    );
    addTearDown(repository.close);

    await _pump(tester, repository);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Archived courses'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark theme keeps course initials readable', (tester) async {
    final repository = FakeCourseRepository(
      now: () => now,
      seed: [
        buildCourse(name: 'Mobile Programming').copyWith(color: '#475569'),
      ],
    );
    addTearDown(repository.close);

    await _pump(tester, repository, theme: AppTheme.dark());

    final initials = tester.widget<Text>(find.text('MP'));
    final background = courseColorFromHex('#475569');
    expect(
      _contrast(initials.style!.color!, background),
      greaterThanOrEqualTo(4.5),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('edits and archives without losing history', (tester) async {
    final repository = FakeCourseRepository(
      now: () => now,
      seed: [buildCourse(name: 'Mobile Programming')],
    );
    addTearDown(repository.close);
    await _pump(tester, repository);

    await tester.tap(find.byTooltip('Course actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('courseNameField')),
      'Flutter Development',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -1400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('courseSaveButton')));
    await tester.pumpAndSettle();
    expect(repository.values.single.name, 'Flutter Development');

    await tester.tap(find.byTooltip('Course actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(find.textContaining('history will be kept'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Archive'));
    await tester.pumpAndSettle();

    expect(repository.values.single.isArchived, isTrue);
    expect(repository.values.single.archivedAt, now);
    expect(find.text('No active courses'), findsOneWidget);
  });

  testWidgets('archived screen restores a course to the active list', (
    tester,
  ) async {
    final repository = FakeCourseRepository(
      now: () => now,
      seed: [
        buildCourse(
          isArchived: true,
          archivedAt: now.subtract(const Duration(days: 1)),
        ),
      ],
    );
    addTearDown(repository.close);
    await _pump(tester, repository);

    await tester.tap(find.text('Archived courses'));
    await tester.pumpAndSettle();
    expect(find.text('Mobile Application Development'), findsOneWidget);
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(find.text('No archived courses'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Mobile Application Development'), findsOneWidget);
    expect(repository.values.single.archivedAt, isNull);
  });
}

Future<void> _pump(
  WidgetTester tester,
  CourseRepository repository, {
  CourseIdGenerator? idGenerator,
  ThemeData? theme,
}) async {
  final overrides = <Override>[
    currentUidProvider.overrideWithValue('student-a'),
    courseRepositoryProvider.overrideWithValue(repository),
    courseClockProvider.overrideWithValue(
      FixedClock(DateTime.utc(2026, 12, 10, 10)),
    ),
    courseIdGeneratorProvider.overrideWithValue(
      idGenerator ?? () => 'new-course',
    ),
  ];
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        home: const CoursesScreen(),
      ),
    ),
  );
  await tester.pump();
}

double _contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  final lighter = first > second ? first : second;
  final darker = first > second ? second : first;
  return (lighter + 0.05) / (darker + 0.05);
}

final class _StreamCourseRepository implements CourseRepository {
  const _StreamCourseRepository(this.stream);

  final Stream<List<Course>> stream;

  @override
  Stream<List<Course>> watchCourses({bool includeArchived = false}) => stream;

  @override
  Future<void> add(Course course) async {}

  @override
  Future<void> archive(String courseId) async {}

  @override
  Future<void> restore(String courseId) async {}

  @override
  Future<void> update(Course course) async {}
}

final class _RecordingFailureCourseRepository implements CourseRepository {
  final addedIds = <String>[];

  @override
  Future<void> add(Course course) async {
    addedIds.add(course.id);
    throw const CourseRepositoryFailure(CourseRepositoryError.unavailable);
  }

  @override
  Future<void> archive(String courseId) async {}

  @override
  Future<void> restore(String courseId) async {}

  @override
  Future<void> update(Course course) async {}

  @override
  Stream<List<Course>> watchCourses({bool includeArchived = false}) =>
      Stream.value(const []);
}

final class _FailingActionCourseRepository implements CourseRepository {
  _FailingActionCourseRepository({
    required DateTime now,
    required Iterable<Course> seed,
    this.archiveFailure,
    this.restoreFailure,
    this.updateFailure,
  }) : _delegate = FakeCourseRepository(now: () => now, seed: seed);

  final FakeCourseRepository _delegate;
  final CourseRepositoryFailure? archiveFailure;
  final CourseRepositoryFailure? restoreFailure;
  final CourseRepositoryFailure? updateFailure;

  List<Course> get values => _delegate.values;

  @override
  Future<void> add(Course course) => _delegate.add(course);

  @override
  Future<void> archive(String courseId) async {
    if (archiveFailure case final failure?) throw failure;
    await _delegate.archive(courseId);
  }

  @override
  Future<void> restore(String courseId) async {
    if (restoreFailure case final failure?) throw failure;
    await _delegate.restore(courseId);
  }

  @override
  Future<void> update(Course course) async {
    if (updateFailure case final failure?) throw failure;
    await _delegate.update(course);
  }

  @override
  Stream<List<Course>> watchCourses({bool includeArchived = false}) =>
      _delegate.watchCourses(includeArchived: includeArchived);

  Future<void> close() => _delegate.close();
}
