import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/calendar/presentation/screens/class_form_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/study_availability_screen.dart';
import 'package:studyflow/features/calendar/providers/calendar_providers.dart';
import 'package:studyflow/features/courses/presentation/screens/add_edit_course_screen.dart';
import 'package:studyflow/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:studyflow/features/planner/presentation/screens/session_details_screen.dart';
import 'package:studyflow/features/profile/presentation/screens/profile_screen.dart';
import 'package:studyflow/features/statistics/presentation/screens/statistics_screen.dart';
import 'package:studyflow/features/tasks/presentation/screens/add_edit_task_screen.dart';
import 'package:studyflow/features/tasks/presentation/screens/task_details_screen.dart';
import 'package:studyflow/models/models.dart';

import '../models/calendar_fixtures.dart';
import '../models/model_fixtures.dart';
import 'dashboard_fakes.dart';

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  late DashboardData data;
  late List<String> opened;
  setUp(() {
    data = DashboardData();
    opened = [];
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(Duration.zero);
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
    Size size = const Size(1080, 4200),
    double ratio = 2.625,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = ratio;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: data.overridesList,
        retry: (_, _) => null,
        child: MaterialApp(
          theme: brightness == Brightness.light
              ? AppTheme.light()
              : AppTheme.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: DashboardScreen(
            onOpenTasks: () => opened.add('tasks'),
            onOpenCalendar: () => opened.add('calendar'),
            onOpenPlanner: () => opened.add('planner'),
            onScanTask: () => opened.add('scan'),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Finder key(String name) => find.byKey(Key(name));
  Finder inKey(String name, String text) =>
      find.descendant(of: key(name), matching: find.textContaining(text));

  testWidgets('a new account gets a useful start instead of empty lists', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Thu, Dec 10'), findsOneWidget);
    expect(find.text('Good afternoon, Maya'), findsOneWidget);
    expect(inKey('dashboardSetup', '0 of 4 done'), findsOneWidget);
    expect(inKey('dashboardToday', 'No sessions planned today'), findsOne);
    expect(inKey('dashboardNext', 'No study plan yet'), findsOneWidget);
    expect(
      inKey('dashboardClasses', 'No classes in your timetable yet'),
      findsOneWidget,
    );
    expect(inKey('dashboardUpcoming', 'all caught up'), findsOneWidget);
    expect(inKey('dashboardWeek', 'No activity yet'), findsOneWidget);
    expect(key('dashboardOverdue'), findsNothing);
    expect(key('dashboardReplan'), findsNothing);
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('each setup step opens its screen, and done steps do not', (
    tester,
  ) async {
    data.courses.value = [buildCourse()];
    await pump(tester);
    expect(inKey('dashboardSetup', '1 of 4 done'), findsOneWidget);
    expect(
      tester.widget<ListTile>(key('setup-course')).onTap,
      isNull,
      reason: 'done',
    );
    for (final (name, screen) in [
      ('setup-class', ClassFormScreen),
      ('setup-availability', StudyAvailabilityScreen),
      ('setup-task', AddEditTaskScreen),
    ]) {
      await tester.tap(key(name));
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsOneWidget, reason: name);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);
    }
    data.courses.value = [];
    await settle(tester);
    await tester.tap(key('setup-course'));
    await tester.pumpAndSettle();
    expect(find.byType(AddEditCourseScreen), findsOneWidget);
  });

  testWidgets('a populated day shows real data in every section', (
    tester,
  ) async {
    data.populate();
    data.tasks.value = [
      buildAcademicTask(
        id: 'late',
        taskDeadline: dashboardNow.subtract(const Duration(days: 1)),
      ).copyWith(title: 'Late report'),
      buildAcademicTask(),
      buildAcademicTask(
        id: 'tomorrow',
        taskDeadline: dashboardNow.add(const Duration(days: 1)),
      ).copyWith(title: 'Reading notes'),
    ];
    await pump(tester);
    expect(key('dashboardSetup'), findsNothing);
    expect(inKey('dashboardToday', '33%'), findsOneWidget);
    expect(inKey('dashboardToday', '1 of 3 sessions'), findsOneWidget);
    expect(inKey('dashboardToday', '1 h 30 min studied'), findsOneWidget);
    expect(inKey('dashboardNext', 'Build the shared models'), findsOneWidget);
    expect(inKey('dashboardNext', '13:00–13:50'), findsOneWidget);
    expect(inKey('dashboardOverdue', 'Overdue (1)'), findsOneWidget);
    expect(inKey('dashboardOverdue', 'Late report'), findsOneWidget);
    expect(inKey('dashboardClasses', 'Lecture · Hall B12'), findsOneWidget);
    expect(inKey('dashboardClasses', '09:00–10:30'), findsOneWidget);
    expect(inKey('dashboardUpcoming', 'Today · 16:30'), findsOneWidget);
    expect(inKey('dashboardUpcoming', 'Tomorrow · 12:00'), findsOneWidget);
    expect(inKey('dashboardUpcoming', '1 task due later today'), findsOne);
    expect(inKey('dashboardWeek', '0 of 3 tasks'), findsOneWidget);
    expect(inKey('dashboardWeek', '1 h 30 min studied'), findsOneWidget);
  });

  testWidgets('long lists show four tasks and count them all', (tester) async {
    data.populate();
    data.tasks.value = [
      for (var i = 1; i <= 6; i++) ...[
        buildAcademicTask(
          id: 'over-$i',
          taskDeadline: dashboardNow.subtract(Duration(days: i)),
        ),
        buildAcademicTask(
          id: 'up-$i',
          taskDeadline: dashboardNow.add(Duration(days: i)),
        ),
      ],
    ];
    await pump(tester);
    expect(inKey('dashboardOverdue', 'Overdue (6)'), findsOneWidget);
    for (final section in ['dashboardOverdue', 'dashboardUpcoming']) {
      expect(
        find.descendant(of: key(section), matching: find.byType(ListTile)),
        findsNWidgets(4),
        reason: section,
      );
    }
    // The oldest overdue task comes first.
    expect(key('task-over-6'), findsOneWidget);
    expect(key('task-over-1'), findsNothing);
  });

  testWidgets('quick actions and links open the right place', (tester) async {
    data.populate();
    data.tasks.value = [
      buildAcademicTask(
        taskDeadline: dashboardNow.subtract(const Duration(days: 1)),
      ),
    ];
    data.planner.value = const PlannerState(
      inputRevision: 5,
      planRevision: 1,
      generatedFromInputRevision: 1,
    );
    await pump(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(DashboardScreen)),
    );
    container.listen(calendarViewProvider, (_, _) {});
    container
        .read(calendarViewProvider.notifier)
        .select(LocalDate(2026, 12, 25));
    for (final (name, tab) in [
      ('dashboardScan', 'scan'),
      ('dashboardPlan', 'planner'),
      ('dashboardReplan', 'planner'),
      ('dashboardClassesLink', 'calendar'),
      ('dashboardOverdueLink', 'tasks'),
      ('dashboardUpcomingLink', 'tasks'),
    ]) {
      await tester.tap(key(name));
      expect(opened.last, tab, reason: name);
    }
    expect(opened, hasLength(6));
    expect(
      container.read(calendarViewProvider).selected,
      isNull,
      reason: "today's classes are on today's page",
    );

    for (final (name, screen) in [
      ('dashboardAdd', AddEditTaskScreen),
      ('dashboardStatistics', StatisticsScreen),
      ('dashboardWeekLink', StatisticsScreen),
      ('profileButton', ProfileScreen),
      ('dashboardOpenSession', SessionDetailsScreen),
      ('task-task-1', TaskDetailsScreen),
    ]) {
      await tester.tap(key(name));
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsOneWidget, reason: name);
      await tester.binding.handlePopRoute(); // Android Back
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsNothing, reason: name);
      expect(find.byType(DashboardScreen), findsOneWidget);
    }
  });

  // The navigator ignores taps while a screen opens; there is no guard here.
  for (final gap in [0, 1, 20, 50, 150]) {
    testWidgets('a second tap after $gap ms opens nothing more', (
      tester,
    ) async {
      data.populate();
      await pump(tester);
      for (final (name, screen) in [
        ('dashboardAdd', AddEditTaskScreen),
        ('dashboardStatistics', StatisticsScreen),
        ('profileButton', ProfileScreen),
        ('dashboardOpenSession', SessionDetailsScreen),
        ('task-task-1', TaskDetailsScreen),
      ]) {
        final at = tester.getCenter(key(name));
        await tester.tapAt(at);
        if (gap > 0) await tester.pump(Duration(milliseconds: gap));
        await tester.tapAt(at);
        await tester.pumpAndSettle();
        expect(
          find.byType(screen, skipOffstage: false),
          findsOne,
          reason: name,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(DashboardScreen), findsOneWidget, reason: name);
      }
    });
  }

  testWidgets('section links sit at the right edge of their card', (
    tester,
  ) async {
    data.populate();
    await pump(tester);
    for (final name in ['Classes', 'Upcoming', 'Week']) {
      final section = key('dashboard$name');
      expect(
        tester.getRect(key('dashboard${name}Link')).right,
        tester.getRect(section).right,
        reason: name,
      );
    }
  });

  testWidgets('a failed section offers a retry and leaves the others alone', (
    tester,
  ) async {
    data.populate();
    data.classes.failing = true;
    await pump(tester);
    expect(
      inKey('dashboardClasses', "Could not load today's classes"),
      findsOneWidget,
    );
    expect(find.textContaining('read failed'), findsNothing);
    expect(inKey('dashboardUpcoming', 'Build the shared'), findsOneWidget);
    expect(inKey('dashboardToday', '33%'), findsOneWidget);
    data.classes.failing = false;
    await tester.tap(key('dashboardClassesRetry'));
    await settle(tester);
    expect(inKey('dashboardClasses', 'Hall B12'), findsOneWidget);
  });

  testWidgets('without any data the page still works', (tester) async {
    data.populate();
    for (final source in data.sources) {
      source.failing = true;
    }
    await pump(tester);
    expect(find.text('Home'), findsOneWidget);
    expect(find.textContaining('Could not load'), findsNWidgets(5));
    expect(
      tester.widget<ButtonStyleButton>(key('dashboardAdd')).enabled,
      isFalse,
      reason: 'the profile time zone is unknown',
    );
  });

  for (final (name, needs) in <(String, List<Source<Object?>> Function())>[
    ('Classes', () => [data.profile, data.courses, data.classes]),
    ('Upcoming', () => [data.profile, data.courses, data.tasks]),
    (
      'Next',
      () => [
        data.profile,
        data.courses,
        data.tasks,
        data.settings,
        data.weekly,
        data.overrides,
        data.planner,
        data.sessions,
      ],
    ),
    for (final name in ['Today', 'Week'])
      (
        name,
        () => [
          data.profile,
          data.courses,
          data.tasks,
          data.logs,
          data.sessions,
        ],
      ),
  ]) {
    testWidgets("$name's own retry reads everything it needs again", (
      tester,
    ) async {
      data.populate();
      for (final source in needs()) {
        source.failing = true;
      }
      await pump(tester);
      expect(inKey('dashboard$name', 'Could not load'), findsOneWidget);
      for (final source in needs()) {
        source.failing = false;
      }
      await tester.tap(key('dashboard${name}Retry'));
      await settle(tester);
      expect(inKey('dashboard$name', 'Could not load'), findsNothing);
      expect(inKey('dashboard$name', 'Loading'), findsNothing);
    });
  }

  testWidgets('loading shows no numbers and no empty messages', (tester) async {
    for (final source in data.sources) {
      source.waiting = true;
    }
    await pump(tester);
    expect(find.text('Loading…'), findsNWidgets(5));
    for (final text in ['No ', '0 ', '%', 'Set up']) {
      expect(find.textContaining(text), findsNothing, reason: text);
    }
  });

  testWidgets('coming back to the app reads the clock again', (tester) async {
    data.populate();
    await pump(tester);
    expect(find.text('Thu, Dec 10'), findsOneWidget);
    expect(key('dashboardReplan'), findsNothing);
    data.clock.value = dashboardNow.add(const Duration(days: 1));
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
    await settle(tester);
    expect(find.text('Fri, Dec 11'), findsOneWidget);
    expect(inKey('dashboardToday', 'No sessions planned today'), findsOne);
    expect(inKey('dashboardClasses', 'No classes today'), findsOneWidget);
    expect(
      key('dashboardReplan'),
      findsOneWidget,
      reason: 'both sessions were missed meanwhile',
    );
  });

  testWidgets('saving a task on the add form is confirmed on Home', (
    tester,
  ) async {
    data.populate();
    await pump(tester);
    await tester.tap(key('dashboardAdd'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(AddEditTaskScreen))).pop(true);
    await tester.pumpAndSettle();
    expect(find.text('Task added.'), findsOneWidget);
  });

  testWidgets('a session that no longer fits says so until it starts', (
    tester,
  ) async {
    data.populate();
    data.weekly.value = StudyAvailability(days: {}, updatedAt: updatedAt);
    data.sessions.value = [buildSession('on', hours: 1)];
    await pump(tester);
    expect(inKey('dashboardNext', 'Conflict'), findsOneWidget);
    // As in the planner, a running session is not checked any more.
    data.clock.value = dashboardNow.add(const Duration(hours: 1));
    await tester.pump(const Duration(hours: 1));
    await settle(tester);
    expect(inKey('dashboardNext', 'Now'), findsOneWidget);
    expect(inKey('dashboardNext', 'Conflict'), findsNothing);
  });

  for (final brightness in Brightness.values) {
    testWidgets('meets accessibility guidelines (${brightness.name})', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      data.populate();
      data.tasks.value = [
        buildAcademicTask(
          id: 'late',
          taskDeadline: dashboardNow.subtract(const Duration(days: 1)),
        ),
        buildAcademicTask(),
      ];
      data.classes.value = [
        ...data.classes.value,
        buildTimetableClass(id: 'other', dayOfWeek: DateTime.friday),
      ];
      data.planner.value = const PlannerState(
        inputRevision: 5,
        planRevision: 1,
        generatedFromInputRevision: 1,
      );
      await pump(tester, brightness: brightness);
      await tester.pumpAndSettle(); // Buttons fade in once the profile loads.
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      data.classes.value = [];
      await settle(tester);
      expect(key('dashboardSetup'), findsOneWidget);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      semantics.dispose();
    });
  }

  for (final populated in [true, false]) {
    testWidgets('a small phone with 2x text and long names does not overflow '
        '(${populated ? 'populated' : 'new account'})', (tester) async {
      const long = 'Advanced Human Computer Interaction Laboratory Practicum';
      data.profile.value = data.profile.value!.copyWith(
        fullName: 'Bartholomewalexandrosmaximilian Adel',
      );
      if (populated) {
        data.populate();
        data.courses.value = [
          Course(
            id: 'course-1',
            name: long,
            difficulty: CourseDifficulty.hard,
            color: '#635BDB',
            isArchived: false,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
        ];
        data.tasks.value = [
          for (final days in [-1, 1])
            buildAcademicTask(
              id: 't$days',
              taskDeadline: dashboardNow.add(Duration(days: days)),
            ).copyWith(title: '$long $long'),
        ];
        data.sessions.value = [buildSession('s', hours: 1, taskId: 't1')];
        // Shows the replan banner and the conflict.
        data.weekly.value = StudyAvailability(days: {}, updatedAt: updatedAt);
        data.planner.value = const PlannerState(
          inputRevision: 5,
          planRevision: 1,
          generatedFromInputRevision: 1,
        );
      }
      await pump(tester, size: const Size(320, 568), ratio: 1, textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        key('dashboardWeek'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
