import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/dashboard/providers/dashboard_providers.dart';
import 'package:studyflow/features/statistics/domain/study_statistics.dart';
import 'package:studyflow/features/statistics/providers/statistics_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/calendar_fixtures.dart';
import '../models/model_fixtures.dart';
import 'dashboard_fakes.dart';

const _today = (period: StatisticsPeriod.today, courseId: null);
const _week = (period: StatisticsPeriod.last7Days, courseId: null);

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  late DashboardData data;
  late ProviderContainer container;

  setUp(() {
    data = DashboardData();
    container = ProviderContainer(
      overrides: data.overridesList,
      retry: (_, _) => null,
    );
  });

  /// Keeps [provider] alive as the screen does; disposes it in the test, so
  /// a timer left behind fails the test.
  T read<T>(ProviderListenable<T> provider) => container.read(provider);

  /// Lets stream events and provider updates arrive without moving time.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(Duration.zero);
    }
  }

  Future<void> open(WidgetTester tester) async {
    for (final provider in <ProviderListenable<Object?>>[
      dashboardNowProvider,
      dashboardHeaderProvider,
      dashboardClassesProvider,
      dashboardDeadlinesProvider,
      dashboardPlanProvider,
      dashboardSetupProvider,
      studyStatisticsProvider(_today),
      studyStatisticsProvider(_week),
    ]) {
      container.listen(provider, (_, _) {});
    }
    await settle(tester);
  }

  /// Moves the clock and lets the timers of that time run.
  Future<void> elapse(WidgetTester tester, Duration duration) async {
    data.clock.value = data.clock.value.add(duration);
    await tester.pump(duration);
    await settle(tester);
  }

  void test(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, (tester) async {
        await body(tester);
        container.dispose();
        await settle(tester);
      });

  test('a new account has empty sections and four open setup steps', (
    tester,
  ) async {
    await open(tester);
    expect(read(dashboardClassesProvider).requireValue.today, isEmpty);
    expect(read(dashboardClassesProvider).requireValue.hasTimetable, isFalse);
    expect(read(dashboardDeadlinesProvider).requireValue.overdue, isEmpty);
    expect(read(dashboardDeadlinesProvider).requireValue.upcoming, isEmpty);
    final plan = read(dashboardPlanProvider).requireValue;
    expect((plan.next, plan.hasPlan, plan.needsReplan), (null, false, false));
    expect(read(dashboardSetupProvider).requireValue.doneCount, 0);
    expect(
      read(studyStatisticsProvider(_today)).requireValue.sessionCompletion,
      isNull,
      reason: 'no invented percentage',
    );
  });

  test('each setup step is done as soon as its data exists', (tester) async {
    await open(tester);
    DashboardSetup setup() => read(dashboardSetupProvider).requireValue;
    data.courses.value = [buildCourse()];
    await settle(tester);
    expect((setup().hasCourse, setup().doneCount), (true, 1));
    data.classes.value = [buildTimetableClass()];
    await settle(tester);
    expect((setup().hasClass, setup().doneCount), (true, 2));
    data.weekly.value = buildWeeklyAvailability();
    await settle(tester);
    expect((setup().hasStudyTime, setup().doneCount), (true, 3));
    expect(setup().isDone, isFalse);
    data.tasks.value = [buildAcademicTask()];
    await settle(tester);
    expect((setup().hasTask, setup().isDone), (true, true));
  });

  test('task, class, session, log and course changes are followed', (
    tester,
  ) async {
    data.populate();
    await open(tester);
    List<String> upcoming() => [
      for (final item in read(dashboardDeadlinesProvider).requireValue.upcoming)
        item.task.id,
    ];
    String? next() => read(dashboardPlanProvider).requireValue.next?.session.id;
    StudyStatistics today() =>
        read(studyStatisticsProvider(_today)).requireValue;

    expect(upcoming(), ['task-1']);
    expect(next(), 'next');
    expect((today().completedSessions, today().plannedSessions), (1, 3));
    expect(today().studiedMinutes, 90);

    data.tasks.value = [
      buildAcademicTask(),
      buildAcademicTask(
        id: 'sooner',
        taskDeadline: dashboardNow.add(const Duration(hours: 1)),
      ),
    ];
    await settle(tester);
    expect(upcoming(), ['sooner', 'task-1']);

    data.sessions.value = [
      buildSession('done', hours: -2, status: SessionStatus.completed),
      buildSession('next', hours: 1, status: SessionStatus.completed),
      buildSession('later', hours: 3),
    ];
    data.logs.value = [buildLog('log-1', 90), buildLog('log-2', 50)];
    await settle(tester);
    expect(next(), 'later');
    expect((today().completedSessions, today().studiedMinutes), (2, 140));

    data.classes.value = [];
    await settle(tester);
    expect(read(dashboardClassesProvider).requireValue.today, isEmpty);

    data.courses.value = [
      buildCourse(isArchived: true, archivedAt: dashboardNow),
    ];
    await settle(tester);
    expect(upcoming(), isEmpty);
    expect(next(), isNull);
    // D-052: history stays.
    expect(today().studiedMinutes, 140);
  });

  test('completing a task removes it and its session', (tester) async {
    data.populate();
    await open(tester);
    data.tasks.value = [
      buildAcademicTask(
        status: AcademicTaskStatus.completed,
        completedAt: dashboardNow,
      ).copyWith(remainingMinutes: 0),
    ];
    await settle(tester);
    expect(read(dashboardDeadlinesProvider).requireValue.upcoming, isEmpty);
    expect(read(dashboardPlanProvider).requireValue.next, isNull);
  });

  test('a changed input revision asks for a new plan', (tester) async {
    data.populate();
    await open(tester);
    expect(read(dashboardPlanProvider).requireValue.needsReplan, isFalse);
    data.planner.value = const PlannerState(
      inputRevision: 2,
      planRevision: 1,
      generatedFromInputRevision: 1,
    );
    await settle(tester);
    expect(read(dashboardPlanProvider).requireValue.needsReplan, isTrue);
  });

  test('a session that no longer fits is marked with the reason', (
    tester,
  ) async {
    data.populate();
    await open(tester);
    expect(read(dashboardPlanProvider).requireValue.next!.conflict, isNull);
    data.weekly.value = StudyAvailability(days: {}, updatedAt: updatedAt);
    await settle(tester);
    expect(read(dashboardPlanProvider).requireValue.next!.conflict, isNotNull);
  });

  test('time alone moves a task to overdue and a session on', (tester) async {
    data.populate();
    data.tasks.value = [
      buildAcademicTask(
        taskDeadline: dashboardNow.add(const Duration(minutes: 30)),
      ),
      buildAcademicTask(id: 'far')
          .copyWith(deadline: dashboardNow.add(const Duration(days: 9))),
    ];
    data.sessions.value = [
      buildSession('next', hours: 1, taskId: 'far'),
      buildSession('later', hours: 3, taskId: 'far'),
    ];
    await open(tester);
    final reads = [for (final s in data.sources) s.reads];
    DashboardPlan plan() => read(dashboardPlanProvider).requireValue;

    await elapse(tester, const Duration(minutes: 30));
    expect(
      read(dashboardDeadlinesProvider).requireValue.overdue,
      isEmpty,
      reason: 'due exactly now (D-025)',
    );
    await elapse(tester, const Duration(milliseconds: 1));
    expect(
      read(dashboardDeadlinesProvider).requireValue.overdue.single.task.id,
      'task-1',
    );
    expect(plan().next!.isRunning, isFalse);
    await elapse(tester, const Duration(minutes: 30));
    expect((plan().next!.session.id, plan().next!.isRunning), ('next', true));
    await elapse(tester, const Duration(minutes: 50));
    expect((plan().next!.session.id, plan().next!.isRunning), ('later', false));
    expect(
      [for (final s in data.sources) s.reads],
      reads,
      reason: 'time never reads Firestore again',
    );
  });

  test('noon, evening and midnight change greeting, date and classes', (
    tester,
  ) async {
    data.clock.value = DateTime.utc(2026, 12, 10, 9, 59); // 11:59 in Cairo.
    data.courses.value = [buildCourse()];
    data.classes.value = [
      buildTimetableClass(id: 'thu', dayOfWeek: DateTime.thursday),
      buildTimetableClass(id: 'fri', dayOfWeek: DateTime.friday),
    ];
    data.logs.value = [buildLog('log', 30, at: DateTime.utc(2026, 12, 10, 8))];
    await open(tester);
    (String, String) header() {
      final h = read(dashboardHeaderProvider).requireValue;
      return (h.greeting, '${h.today}');
    }

    String classToday() =>
        read(dashboardClassesProvider)
            .requireValue
            .today
            .single
            .timetableClass
            .id;
    int studied(StatisticsQuery q) =>
        read(studyStatisticsProvider(q)).requireValue.studiedMinutes;

    expect(header(), ('Good morning', '2026-12-10'));
    await elapse(tester, const Duration(minutes: 1));
    expect(header(), ('Good afternoon', '2026-12-10'));
    await elapse(tester, const Duration(hours: 6));
    expect(header(), ('Good evening', '2026-12-10'));
    expect((classToday(), studied(_today), studied(_week)), ('thu', 30, 30));
    await elapse(tester, const Duration(hours: 6));
    expect(header(), ('Good morning', '2026-12-11'));
    expect((classToday(), studied(_today), studied(_week)), ('fri', 0, 30));
  });

  test('a new profile time zone moves the day', (tester) async {
    data.clock.value = DateTime.utc(2026, 12, 10, 21);
    await open(tester);
    expect('${read(dashboardHeaderProvider).requireValue.today}', '2026-12-10');
    data.profile.value = data.profile.value!.copyWith(timeZone: 'Asia/Tokyo');
    await settle(tester);
    final header = read(dashboardHeaderProvider).requireValue;
    expect('${header.today}', '2026-12-11');
    expect(header.greeting, 'Good morning');
  });

  test('one failed read only fails the sections that need it', (tester) async {
    data.populate();
    data.classes.failing = true;
    await open(tester);
    expect(read(dashboardClassesProvider).hasError, isTrue);
    expect(read(dashboardDeadlinesProvider).hasValue, isTrue);
    expect(read(dashboardPlanProvider).hasValue, isTrue);
    expect(read(studyStatisticsProvider(_today)).hasValue, isTrue);
    expect(read(dashboardHeaderProvider).hasValue, isTrue);
  });

  test('an unusable stored zone is an error, never a crash', (tester) async {
    data.populate();
    data.profile.value = data.profile.value!.copyWith(timeZone: 'Mars/Base');
    await open(tester);
    for (final provider in <ProviderListenable<AsyncValue<Object?>>>[
      dashboardHeaderProvider,
      dashboardClassesProvider,
      dashboardDeadlinesProvider,
      dashboardPlanProvider,
      studyStatisticsProvider(_today),
    ]) {
      expect(read(provider).hasError, isTrue, reason: '$provider');
    }
  });

  test('the first name is used, whatever the spacing', (tester) async {
    data.profile.value = data.profile.value!.copyWith(
      fullName: '  Mariam   El Sayed ',
    );
    await open(tester);
    expect(read(dashboardHeaderProvider).requireValue.firstName, 'Mariam');
  });
}
