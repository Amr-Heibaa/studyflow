import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository_failure.dart';
import 'package:studyflow/features/study_tracking/presentation/screens/focus_timer_screen.dart';
import 'package:studyflow/features/study_tracking/presentation/screens/manual_study_log_screen.dart';
import 'package:studyflow/features/study_tracking/providers/study_tracking_providers.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';
import 'fake_study_log_repository.dart';
import 'study_tracking_test_support.dart';

void main() {
  late MutableClock clock;

  setUp(() => clock = MutableClock(DateTime.utc(2026, 12, 16, 10)));

  group('S21 focus timer', () {
    Future<List<Object?>> openTimer(
      WidgetTester tester,
      StudyLogRepository logs,
    ) => _openScreen(
      tester,
      overrides: [
        currentUidProvider.overrideWithValue('student-1'),
        studyTrackingClockProvider.overrideWithValue(clock),
        studyLogIdGeneratorProvider.overrideWithValue(() => 'timer-log-1'),
        studyLogRepositoryProvider.overrideWithValue(logs),
      ],
      screen: const FocusTimerScreen(
        taskId: 'task-1',
        courseId: 'course-1',
        taskTitle: 'Build the shared models',
        courseName: 'Mobile Application Development',
        targetMinutes: 50,
      ),
    );

    testWidgets('start, count down from the clock, finish and log once', (
      tester,
    ) async {
      final logs = FakeStudyLogRepository();
      addTearDown(logs.close);
      final results = await openTimer(tester, logs);

      expect(find.text('50:00'), findsOneWidget);
      expect(find.text('Ready'), findsOneWidget);

      await tester.tap(find.byKey(const Key('focusTimerStartButton')));
      await tester.pump();
      expect(find.text('Focusing'), findsOneWidget);

      // 25 minutes pass (e.g. the app was in the background); one tick
      // repaints with the real elapsed time.
      clock.advance(const Duration(minutes: 25));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('25:00'), findsOneWidget);
      expect(find.text('25 of 50 min focused'), findsOneWidget);

      await tester.tap(find.byKey(const Key('focusTimerFinishButton')));
      await tester.pumpAndSettle();
      expect(find.text('End this session?'), findsOneWidget);
      expect(find.textContaining('You focused for 25 min'), findsOneWidget);

      await tester.tap(find.text('End & log'));
      await tester.pumpAndSettle();

      expect(find.text('Session complete · 25 min logged'), findsOneWidget);
      expect(find.byKey(const Key('focusTimerFinishButton')), findsNothing);
      expect(logs.recordCalls, 1);
      final log = logs.values.single;
      expect(log.actualMinutes, 25);
      expect(log.method, StudyLogMethod.timer);
      expect(log.taskId, 'task-1');

      await tester.tap(find.byKey(const Key('focusTimerDoneButton')));
      await tester.pumpAndSettle();
      expect(results, [true]);
    });

    testWidgets('pause stops the count; resume continues it', (tester) async {
      final logs = FakeStudyLogRepository();
      addTearDown(logs.close);
      await openTimer(tester, logs);

      await tester.tap(find.byKey(const Key('focusTimerStartButton')));
      await tester.pump();
      clock.advance(const Duration(minutes: 10));
      await tester.tap(find.byKey(const Key('focusTimerPauseButton')));
      await tester.pump();
      expect(find.text('Paused'), findsOneWidget);

      clock.advance(const Duration(minutes: 30));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('40:00'), findsOneWidget);

      await tester.tap(find.byKey(const Key('focusTimerResumeButton')));
      await tester.pump();
      clock.advance(const Duration(minutes: 5));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('35:00'), findsOneWidget);
      expect(logs.recordCalls, 0);
    });

    testWidgets('keep going, then leaving and discarding records nothing', (
      tester,
    ) async {
      final logs = FakeStudyLogRepository();
      addTearDown(logs.close);
      final results = await openTimer(tester, logs);

      await tester.tap(find.byKey(const Key('focusTimerStartButton')));
      await tester.pump();
      clock.advance(const Duration(minutes: 12));
      await tester.tap(find.byKey(const Key('focusTimerFinishButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep going'));
      await tester.pumpAndSettle();
      expect(find.text('Focusing'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Leave without saving?'), findsOneWidget);
      await tester.tap(find.text('Discard session'));
      await tester.pumpAndSettle();

      expect(find.byType(FocusTimerScreen), findsNothing);
      expect(results, [false]);
      expect(logs.recordCalls, 0);
    });

    testWidgets('finishing under a minute explains and logs nothing', (
      tester,
    ) async {
      final logs = FakeStudyLogRepository();
      addTearDown(logs.close);
      await openTimer(tester, logs);

      await tester.tap(find.byKey(const Key('focusTimerStartButton')));
      await tester.pump();
      clock.advance(const Duration(seconds: 20));
      await tester.tap(find.byKey(const Key('focusTimerFinishButton')));
      await tester.pumpAndSettle();

      expect(find.text('End this session?'), findsNothing);
      expect(find.textContaining('nothing to log'), findsOneWidget);
      expect(logs.recordCalls, 0);
    });

    testWidgets(
      'over 1440 minutes offers a manual log and logs nothing (D-053)',
      (tester) async {
        final logs = FakeStudyLogRepository();
        addTearDown(logs.close);
        await openTimer(tester, logs);

        await tester.tap(find.byKey(const Key('focusTimerStartButton')));
        await tester.pump();
        clock.advance(const Duration(minutes: 1441));
        await tester.tap(find.byKey(const Key('focusTimerFinishButton')));
        await tester.pumpAndSettle();

        expect(find.text('End this session?'), findsNothing);
        expect(find.text('Timer ran too long'), findsOneWidget);
        expect(find.textContaining('1441 min'), findsOneWidget);
        expect(find.text('Log time manually'), findsOneWidget);

        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();

        expect(logs.recordCalls, 0);
        expect(find.byType(FocusTimerScreen), findsOneWidget);
        expect(find.byKey(const Key('focusTimerResumeButton')), findsOneWidget);
      },
    );
  });

  group('S22 manual study log', () {
    late FakeCourseRepository courses;
    late FakeTaskRepository tasks;

    setUp(() {
      courses = FakeCourseRepository(now: clock.now, seed: [buildCourse()]);
      tasks = FakeTaskRepository(now: clock.now, seed: [buildAcademicTask()]);
    });
    tearDown(() async {
      await courses.close();
      await tasks.close();
    });

    Future<List<Object?>> openLog(
      WidgetTester tester,
      StudyLogRepository logs,
    ) => _openScreen(
      tester,
      overrides: [
        currentUidProvider.overrideWithValue('student-1'),
        courseRepositoryProvider.overrideWithValue(courses),
        taskRepositoryProvider.overrideWithValue(tasks),
        studyTrackingClockProvider.overrideWithValue(clock),
        studyLogIdGeneratorProvider.overrideWithValue(() => 'manual-log-1'),
        studyLogRepositoryProvider.overrideWithValue(logs),
      ],
      screen: const ManualStudyLogScreen(),
    );

    Future<void> chooseCourseAndTask(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('manualLogCourseField')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mobile Application Development').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manualLogTaskField')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Build the shared models').last);
      await tester.pumpAndSettle();
    }

    Future<void> tapSave(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.byKey(const Key('manualLogSaveButton')),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ManualStudyLogScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manualLogSaveButton')));
    }

    testWidgets('shows inline errors and saves nothing for empty input', (
      tester,
    ) async {
      final logs = FakeStudyLogRepository();
      addTearDown(logs.close);
      await openLog(tester, logs);

      await tapSave(tester);
      await tester.pumpAndSettle();

      expect(find.text('Choose a course.'), findsOneWidget);
      expect(find.text('Choose the task you studied for.'), findsOneWidget);
      expect(find.text('Enter how long you studied.'), findsOneWidget);
      expect(logs.recordCalls, 0);
    });

    testWidgets('rejects zero minutes, then saves one manual log', (
      tester,
    ) async {
      final logs = FakeStudyLogRepository();
      addTearDown(logs.close);
      final results = await openLog(tester, logs);
      await chooseCourseAndTask(tester);

      await tester.enterText(
        find.byKey(const Key('manualLogMinutesField')),
        '0',
      );
      await tapSave(tester);
      await tester.pumpAndSettle();
      expect(
        find.text('Enter whole minutes between 1 and 600.'),
        findsOneWidget,
      );
      expect(logs.recordCalls, 0);

      await tester.ensureVisible(find.byKey(const Key('manualLogQuick90')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manualLogQuick90')));
      await tester.ensureVisible(find.byKey(const Key('manualLogDay1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manualLogDay1')));
      await tester.enterText(
        find.byKey(const Key('manualLogNotesField')),
        'Read chapter 3',
      );
      await tapSave(tester);
      await tester.pumpAndSettle();

      expect(results, [true]);
      expect(logs.recordCalls, 1);
      final log = logs.values.single;
      expect(log.id, 'manual-log-1');
      expect(log.courseId, 'course-1');
      expect(log.taskId, 'task-1');
      expect(log.actualMinutes, 90);
      expect(log.method, StudyLogMethod.manual);
      expect(log.notes, 'Read chapter 3');
      expect(log.studiedAt, clock.now().subtract(const Duration(days: 1)));
      expect(
        find.text('Study log saved. Task status unchanged.'),
        findsOneWidget,
      );
    });

    testWidgets('a second tap while saving sends no second request', (
      tester,
    ) async {
      final logs = GatedStudyLogRepository();
      final results = await openLog(tester, logs);
      await chooseCourseAndTask(tester);
      await tester.enterText(
        find.byKey(const Key('manualLogMinutesField')),
        '45',
      );

      await tapSave(tester);
      await tester.pump();
      expect(find.text('Saving…'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('manualLogSaveButton')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(logs.calls, 1);

      logs.release();
      await tester.pumpAndSettle();
      expect(logs.calls, 1);
      expect(logs.stored, hasLength(1));
      expect(results, [true]);
    });

    testWidgets('cancel closes the form without recording', (tester) async {
      final logs = FakeStudyLogRepository();
      addTearDown(logs.close);
      final results = await openLog(tester, logs);
      await chooseCourseAndTask(tester);
      await tester.enterText(
        find.byKey(const Key('manualLogMinutesField')),
        '30',
      );

      await tester.ensureVisible(
        find.byKey(const Key('manualLogCancelButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manualLogCancelButton')));
      await tester.pumpAndSettle();

      expect(find.byType(ManualStudyLogScreen), findsNothing);
      expect(results, [false]);
      expect(logs.recordCalls, 0);
    });

    testWidgets('only open tasks of the chosen course are offered', (
      tester,
    ) async {
      await tasks.add(
        buildAcademicTask(
          id: 'task-done',
          status: AcademicTaskStatus.completed,
          completedAt: clock.now(),
        ).copyWith(title: 'Finished task'),
      );
      final logs = FakeStudyLogRepository();
      addTearDown(logs.close);
      await openLog(tester, logs);

      await tester.tap(find.byKey(const Key('manualLogCourseField')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mobile Application Development').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manualLogTaskField')));
      await tester.pumpAndSettle();

      expect(find.text('Build the shared models'), findsWidgets);
      expect(find.text('Finished task'), findsNothing);
    });
  });

  group('SF-027 failures and remaining-estimate warnings', () {
    late FakeCourseRepository courses;
    late FakeTaskRepository tasks;

    setUp(() {
      courses = FakeCourseRepository(now: clock.now, seed: [buildCourse()]);
      tasks = FakeTaskRepository(
        now: clock.now,
        seed: [buildAcademicTask().copyWith(remainingMinutes: 40)],
      );
    });
    tearDown(() async {
      await courses.close();
      await tasks.close();
    });

    List<Override> overridesFor(StudyLogRepository logs) => [
      currentUidProvider.overrideWithValue('student-1'),
      courseRepositoryProvider.overrideWithValue(courses),
      taskRepositoryProvider.overrideWithValue(tasks),
      studyTrackingClockProvider.overrideWithValue(clock),
      studyLogIdGeneratorProvider.overrideWithValue(() => 'log-1'),
      studyLogRepositoryProvider.overrideWithValue(logs),
    ];

    Future<void> fillForm(WidgetTester tester, String minutes) async {
      await tester.tap(find.byKey(const Key('manualLogCourseField')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mobile Application Development').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manualLogTaskField')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Build the shared models').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('manualLogMinutesField')),
        minutes,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('warns when a manual log uses up the remaining estimate', (
      tester,
    ) async {
      final logs = FakeStudyLogRepository();
      addTearDown(logs.close);
      final results = await _openScreen(
        tester,
        overrides: overridesFor(logs),
        screen: const ManualStudyLogScreen(),
      );

      await fillForm(tester, '30');
      expect(
        find.byKey(const Key('manualLogZeroRemainingWarning')),
        findsNothing,
      );

      await tester.enterText(
        find.byKey(const Key('manualLogMinutesField')),
        '45',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('manualLogZeroRemainingWarning')),
        findsOneWidget,
      );
      expect(find.textContaining('40 min left'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('manualLogSaveButton')),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ManualStudyLogScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manualLogSaveButton')));
      await tester.pumpAndSettle();

      // SF-028: the exhausted-estimate action; "Keep open" changes nothing.
      expect(logs.recordCalls, 1);
      expect(find.text('Remaining estimate used up'), findsOneWidget);
      await tester.tap(find.text('Keep open'));
      await tester.pumpAndSettle();

      expect(results, [true]);
      expect(tasks.values.single.status, AcademicTaskStatus.pending);
    });

    testWidgets('a failed manual save shows why and keeps the form', (
      tester,
    ) async {
      final logs = GatedStudyLogRepository();
      final results = await _openScreen(
        tester,
        overrides: overridesFor(logs),
        screen: const ManualStudyLogScreen(),
      );
      await fillForm(tester, '20');

      await tester.scrollUntilVisible(
        find.byKey(const Key('manualLogSaveButton')),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ManualStudyLogScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manualLogSaveButton')));
      await tester.pump();
      logs.fail(
        const StudyLogRepositoryFailure(StudyLogRepositoryError.unavailable),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          const StudyLogRepositoryFailure(StudyLogRepositoryError.unavailable)
              .message,
        ),
        findsOneWidget,
      );
      expect(find.byType(ManualStudyLogScreen), findsOneWidget);
      expect(results, isEmpty);
      expect(logs.stored, isEmpty);

      // Retrying reuses the same log ID, so it can never store two logs.
      ScaffoldMessenger.of(tester.element(find.byType(ManualStudyLogScreen)))
          .hideCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manualLogSaveButton')));
      await tester.pump();
      logs.release();
      await tester.pumpAndSettle();
      expect(logs.stored.single.id, 'log-1');
      expect(results, [true]);
    });

    testWidgets('a failed timer finish shows why and keeps the time', (
      tester,
    ) async {
      final logs = GatedStudyLogRepository();
      await _openScreen(
        tester,
        overrides: overridesFor(logs),
        screen: const FocusTimerScreen(
          taskId: 'task-1',
          courseId: 'course-1',
          taskTitle: 'Build the shared models',
          targetMinutes: 50,
          remainingMinutes: 40,
        ),
      );

      await tester.tap(find.byKey(const Key('focusTimerStartButton')));
      await tester.pump();
      clock.advance(const Duration(minutes: 45));
      await tester.tap(find.byKey(const Key('focusTimerFinishButton')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('uses up its remaining estimate'),
        findsOneWidget,
      );

      await tester.tap(find.text('End & log'));
      await tester.pump();
      logs.fail(
        const StudyLogRepositoryFailure(StudyLogRepositoryError.deletedTask),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('This task was deleted'), findsOneWidget);
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('05:00'), findsOneWidget);
      expect(logs.stored, isEmpty);
    });
  });

  group('SF-028 planned sessions, lifecycle and exhausted estimate', () {
    late FakeCourseRepository courses;
    late FakeTaskRepository tasks;
    late FakeStudyLogRepository logs;

    setUp(() {
      courses = FakeCourseRepository(now: clock.now, seed: [buildCourse()]);
      tasks = FakeTaskRepository(
        now: clock.now,
        seed: [buildAcademicTask().copyWith(remainingMinutes: 40)],
      );
      logs = FakeStudyLogRepository();
    });
    tearDown(() async {
      await courses.close();
      await tasks.close();
      await logs.close();
    });

    List<Override> overrides() => [
      currentUidProvider.overrideWithValue('student-1'),
      courseRepositoryProvider.overrideWithValue(courses),
      taskRepositoryProvider.overrideWithValue(tasks),
      studyTrackingClockProvider.overrideWithValue(clock),
      studyLogIdGeneratorProvider.overrideWithValue(() => 'standalone-1'),
      studyLogRepositoryProvider.overrideWithValue(logs),
    ];

    const sessionTimer = FocusTimerScreen(
      taskId: 'task-1',
      courseId: 'course-1',
      taskTitle: 'Build the shared models',
      targetMinutes: 50,
      remainingMinutes: 40,
      sessionId: 's-1',
    );

    Future<void> runTimer(WidgetTester tester, Duration focused) async {
      await tester.tap(find.byKey(const Key('focusTimerStartButton')));
      await tester.pump();
      clock.advance(focused);
      await tester.tap(find.byKey(const Key('focusTimerFinishButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('End & log'));
      await tester.pumpAndSettle();
    }

    testWidgets('a session timer logs once with the session ID', (
      tester,
    ) async {
      await _openScreen(tester, overrides: overrides(), screen: sessionTimer);

      await runTimer(tester, const Duration(minutes: 30));

      final log = logs.values.single;
      expect(log.id, StudyLog.idForSession('s-1'));
      expect(log.sessionId, 's-1');
      expect(log.actualMinutes, 30);
      expect(log.method, StudyLogMethod.timer);
      expect(find.text('Session complete · 30 min logged'), findsOneWidget);
      expect(find.text('Remaining estimate used up'), findsNothing);
    });

    testWidgets('an already logged session adds nothing twice', (tester) async {
      await logs.recordStudySession(
        StudyLog(
          id: StudyLog.idForSession('s-1'),
          taskId: 'task-1',
          courseId: 'course-1',
          sessionId: 's-1',
          studiedAt: clock.now(),
          actualMinutes: 50,
          method: StudyLogMethod.manual,
          createdAt: clock.now(),
        ),
      );
      await _openScreen(tester, overrides: overrides(), screen: sessionTimer);

      await runTimer(tester, const Duration(minutes: 20));

      expect(logs.values.single.actualMinutes, 50);
      expect(logs.recordCalls, 2);
      expect(
        find.text('Already logged earlier · no time was added twice'),
        findsOneWidget,
      );
    });

    testWidgets('using up the estimate offers to complete the task', (
      tester,
    ) async {
      await _openScreen(tester, overrides: overrides(), screen: sessionTimer);

      await runTimer(tester, const Duration(minutes: 45));
      expect(find.text('Remaining estimate used up'), findsOneWidget);
      // Logging alone never completes the task (D-040).
      expect(tasks.values.single.status, AcademicTaskStatus.pending);

      await tester.tap(find.text('Mark complete'));
      await tester.pumpAndSettle();

      expect(tasks.values.single.status, AcademicTaskStatus.completed);
      expect(find.text('Task marked complete.'), findsOneWidget);
      expect(logs.values.single.actualMinutes, 45);
    });

    testWidgets('time passed in the background shows on resume', (
      tester,
    ) async {
      await _openScreen(tester, overrides: overrides(), screen: sessionTimer);
      await tester.tap(find.byKey(const Key('focusTimerStartButton')));
      await tester.pump();

      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      clock.advance(const Duration(minutes: 10));
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(); // no tick: the resume itself repaints

      expect(find.text('40:00'), findsOneWidget);
      expect(find.text('Focusing'), findsOneWidget);
      expect(logs.recordCalls, 0);
    });

    testWidgets('SFP-38 a session of an archived course names its course', (
      tester,
    ) async {
      await courses.archive('course-1');
      await _openScreen(
        tester,
        overrides: overrides(),
        screen: const ManualStudyLogScreen(
          initialCourseId: 'course-1',
          initialTaskId: 'task-1',
          initialMinutes: 25,
          sessionId: 's-1',
        ),
      );

      expect(find.text(buildCourse().name), findsOneWidget);
      expect(find.byKey(const Key('manualLogNoCoursesMessage')), findsNothing);
    });

    testWidgets('a session manual log is locked to the session task', (
      tester,
    ) async {
      final results = await _openScreen(
        tester,
        overrides: overrides(),
        screen: const ManualStudyLogScreen(
          initialCourseId: 'course-1',
          initialTaskId: 'task-1',
          initialMinutes: 25,
          sessionId: 's-1',
        ),
      );

      final courseField = tester.widget<DropdownButtonFormField<String>>(
        find.byKey(const Key('manualLogCourseField')),
      );
      final taskField = tester.widget<DropdownButtonFormField<String>>(
        find.byKey(const Key('manualLogTaskField')),
      );
      expect(courseField.onChanged, isNull);
      expect(taskField.onChanged, isNull);

      await tester.scrollUntilVisible(
        find.byKey(const Key('manualLogSaveButton')),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ManualStudyLogScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manualLogSaveButton')));
      await tester.pumpAndSettle();

      final log = logs.values.single;
      expect(log.id, StudyLog.idForSession('s-1'));
      expect(log.sessionId, 's-1');
      expect(log.actualMinutes, 25);
      expect(log.method, StudyLogMethod.manual);
      expect(results, [true]);
    });
  });
}

/// Pushes [screen] from a launcher page and records what it pops with.
Future<List<Object?>> _openScreen(
  WidgetTester tester, {
  required List<Override> overrides,
  required Widget screen,
}) async {
  final results = <Object?>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const Key('openScreen'),
                onPressed: () async {
                  results.add(
                    await Navigator.of(context).push<Object?>(
                      MaterialPageRoute<Object?>(builder: (_) => screen),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('openScreen')));
  await tester.pumpAndSettle();
  return results;
}
