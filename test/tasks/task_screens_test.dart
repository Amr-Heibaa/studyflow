import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/features/tasks/data/task_repository.dart';
import 'package:studyflow/features/tasks/data/task_repository_failure.dart';
import 'package:studyflow/features/tasks/presentation/screens/tasks_screen.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';

void main() {
  setUpAll(TimeZoneBootstrap.initialize);
  final now = DateTime.utc(2026, 12, 12, 10);

  testWidgets('shows empty state and an explained unavailable scanner entry', (
    tester,
  ) async {
    final tasks = FakeTaskRepository(now: () => now);
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await _pump(tester, tasks: tasks, courses: courses);

    expect(find.text('No tasks yet'), findsOneWidget);
    expect(find.byKey(const Key('scannerUnavailableMessage')), findsOneWidget);
    final button = tester.widget<OutlinedButton>(
      find.byKey(const Key('scanTaskButton')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('connected scanner callback is enabled and invoked', (
    tester,
  ) async {
    var scans = 0;
    final tasks = FakeTaskRepository(now: () => now);
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await _pump(
      tester,
      tasks: tasks,
      courses: courses,
      onScanTask: () => scans++,
    );

    await tester.tap(find.byKey(const Key('scanTaskButton')));
    expect(scans, 1);
    expect(find.byKey(const Key('scannerUnavailableMessage')), findsNothing);
  });

  testWidgets('reactively shows task changes and searches by title', (
    tester,
  ) async {
    final tasks = FakeTaskRepository(now: () => now);
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await _pump(tester, tasks: tasks, courses: courses);

    await tasks.add(buildAcademicTask());
    await tester.pumpAndSettle();
    expect(find.text('Build the shared models'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('taskSearchField')), 'missing');
    await tester.pump();
    expect(find.text('No matching tasks'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('taskSearchField')), 'SHARED');
    await tester.pump();
    expect(find.text('Build the shared models'), findsOneWidget);
    final context = tester.element(find.byType(TasksScreen));
    ProviderScope.containerOf(context)
        .read(taskFilterProvider.notifier)
        .clear();
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('taskSearchField')))
          .controller!
          .text,
      isEmpty,
    );
  });

  testWidgets('add form displays required-field errors', (tester) async {
    final tasks = FakeTaskRepository(now: () => now);
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await _pump(tester, tasks: tasks, courses: courses);

    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -1600));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('taskSaveButton')));
    await tester.pump();

    expect(find.text('Enter a positive number of minutes.'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, 1600));
    await tester.pumpAndSettle();
    expect(find.text('Task title is required.'), findsOneWidget);
  });

  testWidgets('no active courses gives a clear next step', (tester) async {
    final tasks = FakeTaskRepository(now: () => now);
    final courses = FakeCourseRepository(now: () => now);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await _pump(tester, tasks: tasks, courses: courses);

    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('noActiveCoursesMessage')), findsOneWidget);
    expect(find.textContaining('Courses tab'), findsOneWidget);
  });

  testWidgets('invalid profile zone still allows task viewing and deletion', (
    tester,
  ) async {
    final task = buildAcademicTask();
    final tasks = FakeTaskRepository(now: () => now, seed: [task]);
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await _pump(
      tester,
      tasks: tasks,
      courses: courses,
      profile: buildStudentProfile().copyWith(timeZone: 'Invalid/Zone'),
    );

    expect(find.textContaining('Deadline unavailable'), findsOneWidget);
    await tester.tap(find.text(task.title));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unavailable — update'), findsOneWidget);
    expect(find.byKey(const Key('deleteTaskButton')), findsOneWidget);
  });

  testWidgets('successful add and edit return visible confirmation messages', (
    tester,
  ) async {
    final tasks = FakeTaskRepository(now: () => now);
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await _pump(tester, tasks: tasks, courses: courses);

    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();
    await _fillRequiredTaskForm(tester, title: 'Algorithms quiz');
    await tester.tap(find.byKey(const Key('taskSaveButton')));
    await tester.pumpAndSettle();

    expect(tasks.values.single.title, 'Algorithms quiz');
    expect(find.text('Task added.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Algorithms quiz'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit task'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('taskTitleField')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('taskTitleField')),
      'Algorithms final quiz',
    );
    await _showTaskSaveButton(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('taskSaveButton')));
    await tester.pumpAndSettle();

    expect(tasks.values.single.title, 'Algorithms final quiz');
    expect(find.text('Task updated.'), findsOneWidget);
  });

  testWidgets('failed add retry reuses one generated task ID', (tester) async {
    final tasks = _RetryTaskRepository(now);
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    var sequence = 0;
    await _pump(
      tester,
      tasks: tasks,
      courses: courses,
      idGenerator: () => 'id-${++sequence}',
    );

    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();
    await _fillRequiredTaskForm(tester, title: 'Retry task');
    await tester.tap(find.byKey(const Key('taskSaveButton')));
    await tester.pumpAndSettle();
    expect(find.textContaining('temporarily unavailable'), findsOneWidget);
    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();

    await _showTaskSaveButton(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('taskSaveButton')));
    await tester.pumpAndSettle();

    expect(tasks.addedIds, ['id-1', 'id-1']);
    expect(sequence, 1);
    expect(tasks.values.single.id, 'id-1');
  });

  testWidgets(
    'completed task metadata edit stays completed with zero workload',
    (tester) async {
      final completedAt = DateTime.utc(2026, 12, 11, 9);
      final completed = buildAcademicTask().copyWith(
        status: AcademicTaskStatus.completed,
        completedAt: completedAt,
        remainingMinutes: 0,
      );
      final tasks = FakeTaskRepository(now: () => now, seed: [completed]);
      final courses = FakeCourseRepository(
        now: () => now,
        seed: [buildCourse()],
      );
      addTearDown(tasks.close);
      addTearDown(courses.close);
      await _pump(tester, tasks: tasks, courses: courses);

      await tester.tap(find.text(completed.title));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit task'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('taskTitleField')),
        'Edited completed task',
      );
      await tester.enterText(find.byKey(const Key('taskEstimateField')), '300');
      await tester.drag(find.byType(ListView), const Offset(0, -1600));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('taskSaveButton')));
      await tester.pumpAndSettle();

      final stored = tasks.values.single;
      expect(stored.title, 'Edited completed task');
      expect(stored.estimatedMinutes, 300);
      expect(stored.remainingMinutes, 0);
      expect(stored.status, AcademicTaskStatus.completed);
      expect(stored.completedAt, completedAt);
      expect(find.text('Task updated.'), findsOneWidget);
    },
  );

  testWidgets('metadata-only form edit preserves a repeated-hour deadline', (
    tester,
  ) async {
    final repeatedInstant = DateTime.utc(2026, 11, 1, 5, 30);
    final task = buildAcademicTask(taskDeadline: repeatedInstant);
    final tasks = FakeTaskRepository(now: () => now, seed: [task]);
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await _pump(
      tester,
      tasks: tasks,
      courses: courses,
      profile: buildStudentProfile().copyWith(timeZone: 'America/New_York'),
    );

    await tester.tap(find.text(task.title));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit task'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('taskTitleField')),
      'Repeated-hour metadata edit',
    );
    await _showTaskSaveButton(tester);
    await tester.tap(find.byKey(const Key('taskSaveButton')));
    await tester.pumpAndSettle();

    expect(tasks.values.single.title, 'Repeated-hour metadata edit');
    expect(tasks.values.single.deadline, repeatedInstant);
    expect(find.text('Task updated.'), findsOneWidget);
  });

  testWidgets('archived-course task must move to an active course to edit', (
    tester,
  ) async {
    final archived = buildCourse(
      id: 'archived',
      name: 'Old course',
      isArchived: true,
      archivedAt: now,
    );
    final active = buildCourse(id: 'active', name: 'Active course');
    final task = buildAcademicTask().copyWith(courseId: archived.id);
    final tasks = FakeTaskRepository(now: () => now, seed: [task]);
    final courses = FakeCourseRepository(
      now: () => now,
      seed: [archived, active],
    );
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await _pump(tester, tasks: tasks, courses: courses);

    await tester.tap(find.text(task.title));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit task'));
    await tester.pumpAndSettle();
    expect(find.textContaining('original course is archived'), findsOneWidget);
    await tester.tap(find.byKey(const Key('taskCourseField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Active course').last);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -1600));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('taskSaveButton')));
    await tester.pumpAndSettle();

    expect(tasks.values.single.courseId, active.id);
  });

  testWidgets('combined filter sheet clears every dropdown and result', (
    tester,
  ) async {
    final matching = buildAcademicTask();
    final other = buildAcademicTask(id: 'task-2').copyWith(
      title: 'Other quiz',
      type: AcademicTaskType.quiz,
      priority: AcademicTaskPriority.low,
    );
    final tasks = FakeTaskRepository(now: () => now, seed: [matching, other]);
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await _pump(tester, tasks: tasks, courses: courses);

    await tester.tap(find.byKey(const Key('taskFilterButton')));
    await tester.pumpAndSettle();
    await _selectDropdown(tester, const Key('taskTypeFilter'), 'Project');
    await _selectDropdown(tester, const Key('taskPriorityFilter'), 'High');
    await tester.tap(find.text('Show results'));
    await tester.pumpAndSettle();
    expect(find.text(matching.title), findsOneWidget);
    expect(find.text(other.title), findsNothing);

    await tester.tap(find.byKey(const Key('taskFilterButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('All types'), findsOneWidget);
    expect(find.text('All priorities'), findsOneWidget);
    await tester.tap(find.text('Show results'));
    await tester.pumpAndSettle();
    expect(find.text(matching.title), findsOneWidget);
    expect(find.text(other.title), findsOneWidget);
  });

  testWidgets('overdue in-progress task uses a text-safe urgent colour', (
    tester,
  ) async {
    final task = buildAcademicTask(
      taskDeadline: now.subtract(const Duration(minutes: 1)),
    ).copyWith(status: AcademicTaskStatus.inProgress);
    final tasks = FakeTaskRepository(now: () => now, seed: [task]);
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await _pump(tester, tasks: tasks, courses: courses);

    final overdue = tester.widget<Text>(find.text('Overdue'));
    final context = tester.element(find.text('Overdue'));
    final surface =
        Theme.of(context).cardTheme.color ??
        Theme.of(context).colorScheme.surfaceContainerLow;
    expect(
      _contrast(overdue.style!.color!, surface),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('complete and delete require confirmation', (tester) async {
    final tasks = FakeTaskRepository(
      now: () => now,
      seed: [buildAcademicTask()],
    );
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await _pump(tester, tasks: tasks, courses: courses);

    await tester.tap(find.text('Build the shared models'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('completeTaskButton')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Study-session progress'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(tasks.values.single.status.name, 'pending');

    await tester.tap(find.byKey(const Key('completeTaskButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Complete'));
    await tester.pumpAndSettle();
    expect(tasks.values.single.status.name, 'completed');

    await tester.tap(find.byKey(const Key('deleteTaskButton')));
    await tester.pumpAndSettle();
    expect(find.textContaining('history is preserved'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(tasks.values.single.isDeleted, isTrue);
  });

  testWidgets('dark theme and a small 2x-text phone do not overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final tasks = FakeTaskRepository(
      now: () => now,
      seed: [buildAcademicTask()],
    );
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);

    await _pump(tester, tasks: tasks, courses: courses, theme: AppTheme.dark());
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Build the shared models'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Edit task'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pump(
  WidgetTester tester, {
  required TaskRepository tasks,
  required FakeCourseRepository courses,
  VoidCallback? onScanTask,
  ThemeData? theme,
  TaskIdGenerator? idGenerator,
  StudentProfile? profile,
}) async {
  final profileRepository = FakeStudentRepository(
    seed: profile ?? buildStudentProfile(),
  );
  addTearDown(profileRepository.close);
  final overrides = <Override>[
    currentUidProvider.overrideWithValue('student-1'),
    studentRepositoryProvider.overrideWithValue(profileRepository),
    taskRepositoryProvider.overrideWithValue(tasks),
    courseRepositoryProvider.overrideWithValue(courses),
    taskClockProvider.overrideWithValue(
      FixedClock(DateTime.utc(2026, 12, 12, 10)),
    ),
    taskIdGeneratorProvider.overrideWithValue(idGenerator ?? () => 'new-task'),
  ];
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        home: TasksScreen(onScanTask: onScanTask),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _fillRequiredTaskForm(
  WidgetTester tester, {
  required String title,
}) async {
  await tester.tap(find.byKey(const Key('taskCourseField')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Mobile Application Development').last);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('taskTitleField')), title);
  await tester.tap(find.byKey(const Key('taskDeadlineDateButton')));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(TextButton, 'OK'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('taskDeadlineTimeButton')));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(TextButton, 'OK'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('taskEstimateField')), '60');
  await _showTaskSaveButton(tester);
  await tester.pumpAndSettle();
}

Future<void> _showTaskSaveButton(WidgetTester tester) async {
  final button = find.byKey(const Key('taskSaveButton'));
  for (var attempt = 0; attempt < 8 && button.evaluate().isEmpty; attempt++) {
    await tester.drag(find.byType(ListView).last, const Offset(0, -300));
    await tester.pumpAndSettle();
  }
  expect(button, findsOneWidget);
  await tester.ensureVisible(button);
  await tester.drag(find.byType(ListView).last, const Offset(0, -160));
  await tester.pumpAndSettle();
}

Future<void> _selectDropdown(WidgetTester tester, Key key, String label) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

double _contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  final lighter = first > second ? first : second;
  final darker = first > second ? second : first;
  return (lighter + 0.05) / (darker + 0.05);
}

final class _RetryTaskRepository implements TaskRepository {
  _RetryTaskRepository(DateTime now)
    : _delegate = FakeTaskRepository(now: () => now);

  final FakeTaskRepository _delegate;
  final List<String> addedIds = [];
  var _shouldFail = true;

  List<AcademicTask> get values => _delegate.values;

  @override
  Future<void> add(AcademicTask task) async {
    addedIds.add(task.id);
    if (_shouldFail) {
      _shouldFail = false;
      throw const TaskRepositoryFailure(TaskRepositoryError.unavailable);
    }
    await _delegate.add(task);
  }

  @override
  Future<void> complete(String taskId) => _delegate.complete(taskId);

  @override
  Future<void> delete(String taskId) => _delegate.delete(taskId);

  @override
  Future<void> update(AcademicTask task) => _delegate.update(task);

  @override
  Stream<List<AcademicTask>> watchTasks({bool includeDeleted = false}) =>
      _delegate.watchTasks(includeDeleted: includeDeleted);

  Future<void> close() => _delegate.close();
}
