import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/statistics/domain/study_statistics.dart';
import 'package:studyflow/features/statistics/presentation/screens/statistics_screen.dart';
import 'package:studyflow/features/statistics/providers/statistics_providers.dart';

import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/providers/calendar_providers.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';

import '../models/model_fixtures.dart';
import '../account_isolation/account_fixtures.dart';

class _Clock implements Clock {
  DateTime value = isolationNow;
  @override
  DateTime now() => value;
}

Future<void> _mount(
  WidgetTester tester,
  TwoAccounts accounts,
  _Clock clock, {
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...accounts.overrides,
        statisticsClockProvider.overrideWithValue(clock),
      ],
      child: MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: const StatisticsScreen(),
      ),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  testWidgets(
    'S23 displays real metrics, period filter, and refreshes at midnight and resume',
    (tester) async {
      final accounts = TwoAccounts(signedIn: accountA);
      final clock = _Clock()..value = DateTime.utc(2026, 12, 10, 20, 59, 50);
      await _mount(tester, accounts, clock);
      expect(find.text('30 min'), findsOneWidget);
      expect(find.text('Last 7 Days'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(StatisticsScreen)),
      );
      final query = (period: StatisticsPeriod.last7Days, courseId: null);
      expect(
        container
            .read(studyStatisticsProvider(query))
            .requireValue
            .window
            .today
            .toString(),
        '2026-12-10',
      );
      await tester.tap(find.byKey(const Key('statisticsPeriod')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last 30 Days').last);
      await tester.pumpAndSettle();
      final month = (period: StatisticsPeriod.last30Days, courseId: null);
      expect(
        container
            .read(studyStatisticsProvider(month))
            .requireValue
            .dailyMinutes
            .length,
        30,
      );
      clock.value = DateTime.utc(2026, 12, 10, 21); // Nairobi midnight
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(
        container
            .read(studyStatisticsProvider(month))
            .requireValue
            .window
            .today
            .toString(),
        '2026-12-11',
      );
      clock.value = DateTime.utc(2026, 12, 11, 21);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        container
            .read(studyStatisticsProvider(month))
            .requireValue
            .window
            .today
            .toString(),
        '2026-12-12',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('clock refreshes only at a deadline boundary, not every second', (
    tester,
  ) async {
    final accounts = TwoAccounts(signedIn: accountA);
    final clock = _Clock();
    final deadline = clock.value.add(const Duration(seconds: 5));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...accounts.overrides,
          statisticsClockProvider.overrideWithValue(clock),
          tasksProvider.overrideWithValue(
            AsyncData([buildAcademicTask(taskDeadline: deadline)]),
          ),
        ],
        child: const MaterialApp(home: StatisticsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(StatisticsScreen)),
    );
    final provider = studyStatisticsProvider((
      period: StatisticsPeriod.last7Days,
      courseId: null,
    ));
    final before = container.read(provider).requireValue;
    expect(before.overdueTasks, 0);

    clock.value = isolationNow.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(container.read(provider).requireValue, same(before));

    clock.value = deadline;
    await tester.pump(const Duration(seconds: 3));
    expect(container.read(provider).requireValue.overdueTasks, 0);

    clock.value = deadline.add(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 2));
    await tester.pump();
    expect(container.read(provider).requireValue.overdueTasks, 1);
    expect(container.read(provider).requireValue.overdueRate, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('loading, safe error, retry, account switch and late data', (
    tester,
  ) async {
    final accounts = TwoAccounts(signedIn: accountA);
    accounts.a.mode = ReadMode.waiting;
    await _mount(tester, accounts, _Clock(), brightness: Brightness.dark);
    expect(find.text('Loading statistics.'), findsOneWidget);
    accounts.a.deliver();
    await tester.pump(const Duration(milliseconds: 50));
    accounts.a.deliver();
    await tester.pumpAndSettle();
    expect(find.text('30 min'), findsOneWidget);
    accounts.b.mode = ReadMode.failing;
    await accounts.signIn(accounts.b);
    await tester.pumpAndSettle();
    expect(find.text('Could not load statistics.'), findsOneWidget);
    expect(find.text('30 min'), findsNothing);
    accounts.a.deliver();
    accounts.b.mode = ReadMode.data;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('45 min'), findsOneWidget);
    expect(find.text('30 min'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'empty account and archived course filter show genuine empty state',
    (tester) async {
      final courses = [
        buildCourse(),
        buildCourse(
          id: 'old',
          name: 'Old',
          isArchived: true,
          archivedAt: updatedAt,
        ),
      ];
      final seen = <StatisticsQuery>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUidProvider.overrideWithValue('test'),
            taskCoursesProvider.overrideWithValue(AsyncData(courses)),
            studyStatisticsProvider.overrideWith((ref, query) {
              seen.add(query);
              return AsyncData(
                StudyStatistics.calculate(
                  courses: courses,
                  tasks: [],
                  logs: [],
                  sessions: [],
                  courseId: query.courseId,
                  window: StatisticsWindow.at(
                    isolationNow,
                    'Africa/Cairo',
                    query.period,
                  ),
                  now: isolationNow,
                ),
              );
            }),
          ],
          child: const MaterialApp(home: StatisticsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No statistics yet'), findsOneWidget);
      expect(find.text('0%'), findsNothing);
      await tester.tap(find.byKey(const Key('statisticsCourse')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Old (archived)').last);
      await tester.pumpAndSettle();
      expect(seen.last.courseId, 'old');
      expect(find.text('No statistics yet'), findsOneWidget);
    },
  );
  test('same-account profile zone change rebuilds the local window', () async {
    final accounts = TwoAccounts(signedIn: accountA);
    var zone = 'America/New_York';
    final now = DateTime.utc(2026, 12, 10, 22);
    final container = ProviderContainer(
      overrides: [
        ...accounts.overrides,
        statisticsClockProvider.overrideWithValue(FixedClock(now)),
        calendarTimeZoneProvider.overrideWith((ref) => AsyncData(zone)),
      ],
    );
    addTearDown(container.dispose);
    final provider = studyStatisticsProvider((
      period: StatisticsPeriod.last7Days,
      courseId: null,
    ));
    container.listen(provider, (_, _) {});
    await pumpEventQueue();
    expect(
      container.read(provider).requireValue.window.today.toString(),
      '2026-12-10',
    );
    zone = 'Africa/Cairo';
    container.invalidate(calendarTimeZoneProvider);
    await pumpEventQueue();
    expect(
      container.read(provider).requireValue.window.today.toString(),
      '2026-12-11',
    );
    expect(container.read(provider).requireValue.studiedMinutes, 30);
  });
}
