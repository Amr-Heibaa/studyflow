import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/presentation/screens/class_form_screen.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/courses/presentation/screens/course_details_screen.dart';
import 'package:studyflow/features/courses/presentation/screens/courses_screen.dart';
import 'package:studyflow/features/courses/presentation/widgets/course_card.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/features/study_tracking/data/in_memory_study_log_repository.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/features/study_tracking/providers/study_tracking_providers.dart';
import 'package:studyflow/features/tasks/presentation/screens/add_edit_task_screen.dart';
import 'package:studyflow/features/tasks/presentation/screens/task_details_screen.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/calendar_fake_repositories.dart';
import '../models/calendar_fixtures.dart';
import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';

/// The time in all the tests.
final _now = DateTime.utc(2026, 12, 10, 10);

/// Makes a study log.
StudyLog _log(String id, int minutes, {String courseId = 'course-1'}) =>
    StudyLog(
      id: id,
      taskId: 'task-1',
      courseId: courseId,
      studiedAt: _now,
      actualMinutes: minutes,
      method: StudyLogMethod.manual,
      createdAt: _now,
    );

/// Study logs that cannot be read.
final class _FailingLogs implements StudyLogRepository {
  @override
  Stream<List<StudyLog>> watchLogs({
    DateTime? from,
    DateTime? until,
    String? taskId,
  }) => Stream.error(Exception('read failed'));

  @override
  Future<StudyLogWriteResult> recordStudySession(StudyLog log) =>
      throw UnimplementedError();
}

/// The fake repositories of one test.
typedef _Fakes = ({FakeTaskRepository tasks, StudyLogRepository logs});

/// Opens the screen with fake data.
Future<_Fakes> _pump(
  WidgetTester tester, {
  bool archived = false,
  List<AcademicTask> tasks = const [],
  List<TimetableClass> classes = const [],
  StudyLogRepository? logs,
  Widget home = const CourseDetailsScreen(courseId: 'course-1'),
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  final fakes = (
    tasks: FakeTaskRepository(now: () => _now, seed: tasks),
    logs: logs ?? InMemoryStudyLogRepository(),
  );
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        currentUidProvider.overrideWithValue('student-1'),
        courseRepositoryProvider.overrideWithValue(
          FakeCourseRepository(
            now: () => _now,
            seed: [
              buildCourse(
                isArchived: archived,
                archivedAt: archived ? _now : null,
              ),
              buildCourse(id: 'course-2', name: 'Databases'),
            ],
          ),
        ),
        taskRepositoryProvider.overrideWithValue(fakes.tasks),
        classRepositoryProvider.overrideWithValue(
          FakeClassRepository(seed: classes),
        ),
        studyLogRepositoryProvider.overrideWithValue(fakes.logs),
        studentRepositoryProvider.overrideWithValue(
          FakeStudentRepository(seed: buildStudentProfile()),
        ),
        taskClockProvider.overrideWithValue(FixedClock(_now)),
      ],
      child: MaterialApp(
        theme: brightness == Brightness.dark
            ? AppTheme.dark()
            : AppTheme.light(),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fakes;
}

/// Scrolls to a widget and taps it.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  final completed = buildAcademicTask(
    id: 'task-2',
    status: AcademicTaskStatus.completed,
    completedAt: updatedAt,
  ).copyWith(title: 'Finished report');

  for (final brightness in Brightness.values) {
    testWidgets('shows only this course\'s data (${brightness.name})', (
      tester,
    ) async {
      final logs = InMemoryStudyLogRepository();
      await logs.recordStudySession(_log('a', 50));
      await logs.recordStudySession(_log('b', 40));
      await logs.recordStudySession(_log('c', 200, courseId: 'course-2'));
      await _pump(
        tester,
        brightness: brightness,
        tasks: [
          buildAcademicTask(),
          completed,
          buildAcademicTask(id: 'other')
              .copyWith(courseId: 'course-2', title: 'Other course task'),
        ],
        classes: [
          buildTimetableClass(),
          buildTimetableClass(
            id: 'other',
            location: 'Other hall',
          ).copyWith(courseId: 'course-2'),
        ],
        logs: logs,
      );

      expect(find.text('Course Instructor'), findsOneWidget);
      expect(find.text('1 h 30 min'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('1 of 2 tasks completed'), findsOneWidget);
      expect(find.text('Monday · Lecture'), findsOneWidget);
      expect(find.textContaining('Hall B12'), findsOneWidget);
      expect(find.text('Build the shared models'), findsOneWidget);
      expect(find.text('Finished report'), findsOneWidget);
      expect(find.text('Other course task'), findsNothing);
      expect(find.textContaining('Other hall'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a new course says it is empty and shows no percentage', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.textContaining('%'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('No tasks yet'), findsOneWidget);
    expect(find.text('No tasks for this course yet.'), findsOneWidget);
    expect(find.text('No weekly classes yet.'), findsOneWidget);
    expect(find.text('0 min'), findsOneWidget);
  });

  testWidgets('progress and study time follow new data', (tester) async {
    final fakes = await _pump(tester, tasks: [buildAcademicTask()]);
    expect(find.text('0%'), findsOneWidget);

    await fakes.tasks.complete('task-1');
    await fakes.logs.recordStudySession(_log('a', 25));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('25 min'), findsOneWidget);

    await fakes.logs.recordStudySession(_log('a', 25));
    await tester.pumpAndSettle();
    expect(find.text('25 min'), findsOneWidget);
  });

  testWidgets('deleting tasks updates progress and keeps their study time', (
    tester,
  ) async {
    final logs = InMemoryStudyLogRepository();
    await logs.recordStudySession(_log('a', 25));
    final fakes = await _pump(
      tester,
      tasks: [buildAcademicTask(), completed],
      logs: logs,
    );
    expect(find.text('50%'), findsOneWidget);

    await fakes.tasks.delete('task-1');
    await tester.pumpAndSettle();
    expect(find.text('1 of 1 tasks completed'), findsOneWidget);
    expect(find.text('25 min'), findsOneWidget);

    await fakes.tasks.delete('task-2');
    await tester.pumpAndSettle();
    expect(find.text('No tasks yet'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(find.text('25 min'), findsOneWidget);
  });

  testWidgets('a task and a class open their own screens', (tester) async {
    await _pump(
      tester,
      tasks: [buildAcademicTask()],
      classes: [buildTimetableClass()],
    );
    await _tap(tester, find.text('Build the shared models'));
    expect(find.byType(TaskDetailsScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Monday · Lecture'));
    final form = tester.widget<ClassFormScreen>(find.byType(ClassFormScreen));
    expect(form.existing!.id, 'class-1');
  });

  testWidgets('new tasks and classes start with this course chosen', (
    tester,
  ) async {
    await _pump(tester);
    await _tap(tester, find.byKey(const Key('courseAddTask')));
    expect(find.byType(AddEditTaskScreen), findsOneWidget);
    expect(find.text('Mobile Application Development'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const Key('courseAddClass')));
    final chip = find.byKey(const Key('classCourse-course-1'));
    expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(CourseDetailsScreen), findsOneWidget);
  });

  testWidgets('an archived course keeps its history and is read-only', (
    tester,
  ) async {
    final logs = InMemoryStudyLogRepository();
    await logs.recordStudySession(_log('a', 45));
    await _pump(
      tester,
      archived: true,
      tasks: [completed],
      classes: [buildTimetableClass()],
      logs: logs,
    );
    expect(find.text('45 min'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Monday · Lecture'), findsOneWidget);
    expect(find.text('Finished report'), findsOneWidget);
    expect(find.textContaining('This course is archived'), findsOneWidget);
    expect(find.byTooltip('Edit course'), findsNothing);
    expect(find.byKey(const Key('courseAddTask')), findsNothing);
    expect(find.byKey(const Key('courseAddClass')), findsNothing);
    await _tap(tester, find.text('Monday · Lecture'));
    expect(find.byType(ClassFormScreen), findsNothing);
  });

  testWidgets('opens from the active and the archived list', (tester) async {
    String openedCourse() => tester
        .widget<CourseDetailsScreen>(find.byType(CourseDetailsScreen))
        .courseId;
    await _pump(tester, archived: true, home: const CoursesScreen());
    await _tap(tester, find.text('Databases'));
    expect(openedCourse(), 'course-2');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Archived courses'));
    await _tap(tester, find.text('Mobile Application Development'));
    expect(openedCourse(), 'course-1');
  });

  testWidgets('a course being restored does not open', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ArchivedCourseCard(
            course: buildCourse(isArchived: true, archivedAt: _now),
            onTap: () => opened++,
            onRestore: () {},
            isRestoring: true,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(ArchivedCourseCard));
    expect(opened, 0);
  });

  testWidgets('a failed read offers a retry; a missing course is explained', (
    tester,
  ) async {
    await _pump(tester, logs: _FailingLogs());
    expect(find.text('Could not load this course.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pump(tester, home: const CourseDetailsScreen(courseId: 'gone'));
    expect(find.text('Course not found'), findsOneWidget);
  });
}
