import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/statistics/domain/study_statistics.dart';
import 'package:studyflow/models/models.dart';

import '../models/model_fixtures.dart';

void main() {
  setUpAll(TimeZoneBootstrap.initialize);
  final now = DateTime.utc(2026, 12, 10, 10);
  final active = buildCourse();
  final archived = buildCourse(
    id: 'old',
    name: 'Old',
    isArchived: true,
    archivedAt: updatedAt,
  );
  AcademicTask task(
    String id, {
    String course = 'course-1',
    bool done = false,
    bool deleted = false,
    DateTime? due,
  }) => buildAcademicTask(
    id: id,
    taskDeadline: due ?? now,
    status: done ? AcademicTaskStatus.completed : AcademicTaskStatus.pending,
    completedAt: done ? updatedAt : null,
    deletedAt: deleted ? updatedAt : null,
  ).copyWith(courseId: course, remainingMinutes: done ? 0 : 30);
  StudyLog log(
    String id,
    DateTime when, {
    String course = 'course-1',
    String taskId = 'deleted',
    int minutes = 25,
  }) => StudyLog(
    id: id,
    taskId: taskId,
    courseId: course,
    studiedAt: when,
    actualMinutes: minutes,
    method: StudyLogMethod.manual,
    createdAt: now.add(const Duration(days: 2)),
  );
  StudySession session(
    String id,
    DateTime start,
    SessionStatus status, {
    String course = 'course-1',
  }) => StudySession(
    id: id,
    taskId: 't',
    courseId: course,
    startAt: start,
    endAt: start.add(const Duration(minutes: 30)),
    plannedMinutes: 30,
    status: status,
    isPinned: true,
    planRevision: 1,
  );

  StudyStatistics stats({
    List<AcademicTask> tasks = const [],
    List<StudyLog> logs = const [],
    List<StudySession> sessions = const [],
    String? course,
    StatisticsPeriod period = StatisticsPeriod.last7Days,
    String zone = 'Africa/Cairo',
    DateTime? at,
  }) => StudyStatistics.calculate(
    courses: [active, archived],
    tasks: tasks,
    logs: logs,
    sessions: sessions,
    courseId: course,
    window: StatisticsWindow.at(at ?? now, zone, period),
    now: at ?? now,
  );

  test('today covers one local day and agrees with the week (SFP-37)', () {
    final logs = [
      log('yesterday', DateTime.utc(2026, 12, 9, 21, 59), minutes: 5),
      log('first', DateTime.utc(2026, 12, 9, 22), minutes: 10),
      log('last', DateTime.utc(2026, 12, 10, 21, 59), minutes: 20),
      log('tomorrow', DateTime.utc(2026, 12, 10, 22), minutes: 40),
    ];
    final sessions = [
      session('y', DateTime.utc(2026, 12, 9, 12), SessionStatus.completed),
      session('done', now, SessionStatus.completed),
      session('left', now, SessionStatus.planned),
      session('gone', now, SessionStatus.cancelled),
    ];
    final today = stats(
      logs: logs,
      sessions: sessions,
      period: StatisticsPeriod.today,
    );
    expect(today.studiedMinutes, 30);
    expect(today.dailyMinutes, {LocalDate(2026, 12, 10): 30});
    expect((today.completedSessions, today.plannedSessions), (1, 2));
    expect(today.sessionCompletion, 0.5);
    final week = stats(logs: logs, sessions: sessions);
    expect(week.dailyMinutes[LocalDate(2026, 12, 10)], today.studiedMinutes);
  });

  test('empty and genuine zero are distinct; completion and overdue use current tasks', () {
    final empty = stats();
    expect(empty.completion, isNull);
    expect(empty.overdueRate, isNull);
    expect(empty.sessionCompletion, isNull);
    expect(empty.studiedMinutes, 0);
    final zero = stats(tasks: [task('1')]);
    expect(zero.completion, 0);
    expect(zero.overdueRate, 0); // equal deadline
    expect(stats(tasks: [task('1', done: true)]).completion, 1);
    expect(
      stats(
        tasks: [task('1', due: now.subtract(const Duration(microseconds: 1)))],
      ).overdueRate,
      1,
    );
  });

  test(
    'weighted progress, archived, deleted and historical logs; course filter',
    () {
      final tasks = [
        task('a', done: true),
        task('b', course: 'old'),
        task('c', course: 'old'),
        task('d', course: 'old', due: now.subtract(const Duration(days: 1))),
        task('deleted', deleted: true, done: true),
      ];
      final logs = [log('x', now, course: 'old'), log('y', now, minutes: 15)];
      final all = stats(tasks: tasks, logs: logs);
      expect((all.completedTasks, all.totalTasks, all.overdueTasks), (1, 4, 1));
      expect(all.completion, .25);
      expect(all.studiedMinutes, 40);
      expect(all.byCourse['old']!.studiedMinutes, 25);
      expect(stats(tasks: tasks, logs: logs, course: 'old').studiedMinutes, 25);
      expect(stats(tasks: tasks, course: 'old').completion, 0);
      expect(
        stats(tasks: tasks, period: StatisticsPeriod.last30Days).completion,
        .25,
      );
    },
  );

  test(
    'moving a task preserves historical log attribution by recorded course',
    () {
      final moved = task('moved', done: true);
      final logs = [
        log('before-move', now, course: 'old', taskId: moved.id, minutes: 25),
        log('after-move', now, taskId: moved.id, minutes: 15),
      ];
      final all = stats(tasks: [moved], logs: logs);
      final historical = stats(tasks: [moved], logs: logs, course: 'old');
      final current = stats(tasks: [moved], logs: logs, course: 'course-1');

      expect(
        (all.completedTasks, all.totalTasks, all.studiedMinutes),
        (1, 1, 40),
      );
      expect(all.dailyMinutes.values.last, 40);
      expect((historical.completedTasks, historical.totalTasks), (0, 0));
      expect(historical.completion, isNull);
      expect(historical.studiedMinutes, 25);
      expect(historical.dailyMinutes.values.last, 25);
      expect((current.completedTasks, current.totalTasks), (1, 1));
      expect(current.completion, 1);
      expect(current.studiedMinutes, 15);
      expect(current.dailyMinutes.values.last, 15);
      expect(all.byCourse['old']!.studiedMinutes, 25);
      expect(all.byCourse['course-1']!.studiedMinutes, 15);
    },
  );

  test('calendar dates include today, exclude tomorrow, count crossing session once', () {
    final window = StatisticsWindow.at(
      now,
      'Africa/Cairo',
      StatisticsPeriod.last7Days,
    );
    expect(window.from, DateTime.utc(2026, 12, 3, 22));
    expect(window.to, DateTime.utc(2026, 12, 10, 22));
    final logs = [
      log('before', window.from.subtract(const Duration(microseconds: 1))),
      log('start', window.from),
      log('end', window.to),
      log('today', window.to.subtract(const Duration(minutes: 1))),
    ];
    final sessions = [
      session('done', window.from, SessionStatus.completed),
      session('missed', now, SessionStatus.missed),
      session(
        'late',
        window.to.subtract(const Duration(minutes: 15)),
        SessionStatus.planned,
      ),
      session('cancel', now, SessionStatus.cancelled),
      session('tomorrow', window.to, SessionStatus.planned),
    ];
    final result = stats(logs: logs, sessions: [...sessions, sessions.first]);
    expect(result.studiedMinutes, 50);
    expect(result.dailyMinutes.values.first, 25);
    expect(result.dailyMinutes.values.last, 25);
    expect(result.dailyMinutes.length, 7);
    expect((result.plannedSessions, result.completedSessions), (3, 1));
    expect(result.sessionCompletion, closeTo(1 / 3, 1e-9));
    expect(
      stats(logs: logs, period: StatisticsPeriod.last30Days).studiedMinutes,
      75,
    );
  });

  test('DST spring/fall windows use calendar dates, not fixed hours', () {
    final spring = StatisticsWindow.at(
      DateTime.utc(2026, 3, 9, 12),
      'America/New_York',
      StatisticsPeriod.last7Days,
    );
    expect(spring.to.difference(spring.from).inHours, 167);
    final fall = StatisticsWindow.at(
      DateTime.utc(2026, 11, 2, 12),
      'America/New_York',
      StatisticsPeriod.last7Days,
    );
    expect(fall.to.difference(fall.from).inHours, 169);
    final ny = StatisticsWindow.at(
      DateTime.utc(2026, 12, 10, 22),
      'America/New_York',
      StatisticsPeriod.last7Days,
    );
    final cairo = StatisticsWindow.at(
      DateTime.utc(2026, 12, 10, 22),
      'Africa/Cairo',
      StatisticsPeriod.last7Days,
    );
    expect(ny.today, LocalDate(2026, 12, 10));
    expect(cairo.today, LocalDate(2026, 12, 11));
  });
}
