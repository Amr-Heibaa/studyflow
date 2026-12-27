// SFP-38: the S11 -> S22 entry point ("Log study time" on Task details).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/study_tracking/presentation/screens/manual_study_log_screen.dart';
import 'package:studyflow/features/study_tracking/providers/study_tracking_providers.dart';
import 'package:studyflow/features/tasks/presentation/screens/task_details_screen.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';
import '../study_tracking/fake_study_log_repository.dart';

final _now = DateTime.utc(2026, 12, 12, 10);
const _logTime = Key('logTimeButton');

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  testWidgets('logs time for the open task and returns to it', (tester) async {
    final logs = await _pump(tester, task: buildAcademicTask());

    await tester.tap(find.byKey(_logTime));
    await tester.pumpAndSettle();
    expect(find.byType(ManualStudyLogScreen), findsOneWidget);
    // Course and task are already chosen.
    await tester.enterText(
      find.byKey(const Key('manualLogMinutesField')),
      '25',
    );
    final save = find.byKey(const Key('manualLogSaveButton'));
    await tester.scrollUntilVisible(
      save,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    final log = logs.values.single;
    expect(
      (log.taskId, log.courseId, log.sessionId, log.actualMinutes, log.method),
      (
        buildAcademicTask().id,
        buildAcademicTask().courseId,
        null,
        25,
        StudyLogMethod.manual,
      ),
    );
    expect(find.byType(ManualStudyLogScreen), findsNothing);
    expect(find.byType(TaskDetailsScreen), findsOneWidget);
    expect(find.textContaining('Study log saved'), findsOneWidget);
  });

  testWidgets('Back from the form logs nothing', (tester) async {
    final logs = await _pump(tester, task: buildAcademicTask());
    await tester.tap(find.byKey(_logTime));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailsScreen), findsOneWidget);
    expect(logs.recordCalls, 0);
  });

  // S22 lists only open tasks of active courses, so it could not save these.
  testWidgets('a completed task offers no log entry', (tester) async {
    await _pump(
      tester,
      task: buildAcademicTask().copyWith(
        status: AcademicTaskStatus.completed,
        completedAt: _now,
        remainingMinutes: 0,
      ),
    );
    expect(find.byKey(const Key('deleteTaskButton')), findsOneWidget);
    expect(find.byKey(_logTime), findsNothing);
  });

  testWidgets('a task of an archived course offers no log entry', (
    tester,
  ) async {
    await _pump(
      tester,
      task: buildAcademicTask(),
      course: buildCourse(isArchived: true, archivedAt: _now),
    );
    expect(find.byKey(const Key('deleteTaskButton')), findsOneWidget);
    expect(find.byKey(_logTime), findsNothing);
  });
}

Future<FakeStudyLogRepository> _pump(
  WidgetTester tester, {
  required AcademicTask task,
  Course? course,
}) async {
  final tasks = FakeTaskRepository(now: () => _now, seed: [task]);
  final courses = FakeCourseRepository(
    now: () => _now,
    seed: [course ?? buildCourse()],
  );
  final logs = FakeStudyLogRepository();
  addTearDown(tasks.close);
  addTearDown(courses.close);
  addTearDown(logs.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUidProvider.overrideWithValue('student-1'),
        taskRepositoryProvider.overrideWithValue(tasks),
        courseRepositoryProvider.overrideWithValue(courses),
        studyLogRepositoryProvider.overrideWithValue(logs),
        studyTrackingClockProvider.overrideWithValue(FixedClock(_now)),
        taskClockProvider.overrideWithValue(FixedClock(_now)),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: TaskDetailsScreen(taskId: task.id, timeZoneId: 'Africa/Cairo'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return logs;
}
