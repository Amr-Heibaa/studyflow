import '../../../core/utils/time_zone_converter.dart';
import '../../../models/models.dart';
import '../../planner/data/planner_profile_time.dart' show profileDayBoundary;
import 'course_progress.dart';

enum StatisticsPeriod {
  /// The dashboard card only (D-054); S23 offers the two periods below.
  today(1),
  last7Days(7),
  last30Days(30);

  const StatisticsPeriod(this.days);
  final int days;
}

/// Calendar-day window; the boundary resolver is shared with the accepted
/// planner so midnight gaps and repeated midnights use the same semantics.
final class StatisticsWindow {
  StatisticsWindow._(
    this.today,
    this.firstDay,
    this.from,
    this.to,
    this.timeZone,
  );

  factory StatisticsWindow.at(
    DateTime now,
    String timeZone,
    StatisticsPeriod period,
  ) {
    final today = LocalDate.fromDateTime(
      TimeZoneConverter.utcToLocal(now, timeZone),
    );
    final first = today.addDays(1 - period.days);
    return StatisticsWindow._(
      today,
      first,
      profileDayBoundary(first, timeZone),
      profileDayBoundary(today.addDays(1), timeZone),
      timeZone,
    );
  }

  final LocalDate today;
  final LocalDate firstDay;
  final DateTime from;
  final DateTime to;
  final String timeZone;

  bool contains(DateTime instant) =>
      !instant.isBefore(from) && instant.isBefore(to);
  LocalDate dateOf(DateTime instant) =>
      LocalDate.fromDateTime(TimeZoneConverter.utcToLocal(instant, timeZone));
}

typedef StatisticsQuery = ({StatisticsPeriod period, String? courseId});

/// Read-only S23/SFP-37 contract. All task metrics describe current state;
/// activity metrics refer to [window]. No proposal or workload is an input.
final class StudyStatistics {
  StudyStatistics._({
    required this.window,
    required this.courses,
    required this.courseId,
    required this.completedTasks,
    required this.totalTasks,
    required this.overdueTasks,
    required this.studiedMinutes,
    required this.plannedSessions,
    required this.completedSessions,
    required this.dailyMinutes,
    required this.byCourse,
  });

  factory StudyStatistics.calculate({
    required Iterable<Course> courses,
    required Iterable<AcademicTask> tasks,
    required Iterable<StudyLog> logs,
    required Iterable<StudySession> sessions,
    required String? courseId,
    required StatisticsWindow window,
    required DateTime now,
  }) {
    final allCourses = List<Course>.unmodifiable(courses);
    bool inScope(String id) => courseId == null || courseId == id;
    final selectedTasks = tasks
        .where((task) => inScope(task.courseId))
        .toList();
    // D-050: repository transactions guarantee unique persisted log IDs.
    // Filter by historical course and date only; no deduplication or task join.
    final selectedLogs = logs.where(
      (log) => inScope(log.courseId) && window.contains(log.studiedAt),
    );
    final ids = <String>{
      for (final course in allCourses)
        if (inScope(course.id)) course.id,
      for (final task in selectedTasks) task.courseId,
      for (final log in selectedLogs) log.courseId,
    };
    final byCourse = {
      for (final id in ids)
        id: CourseProgress.of(id, tasks: selectedTasks, logs: selectedLogs),
    };
    final completed = byCourse.values.fold(
      0,
      (sum, v) => sum + v.completedTasks,
    );
    final total = byCourse.values.fold(0, (sum, v) => sum + v.totalTasks);
    final studied = byCourse.values.fold(0, (sum, v) => sum + v.studiedMinutes);
    final daily = <LocalDate, int>{
      for (
        var day = window.firstDay;
        !day.isAfter(window.today);
        day = day.addDays(1)
      )
        day: 0,
    };
    for (final log in selectedLogs) {
      final date = window.dateOf(log.studiedAt);
      daily[date] = (daily[date] ?? 0) + log.actualMinutes;
    }
    final accepted = <String, StudySession>{};
    for (final session in sessions) {
      if (inScope(session.courseId) &&
          session.status != SessionStatus.cancelled &&
          window.contains(session.startAt)) {
        accepted.putIfAbsent(session.id, () => session);
      }
    }
    return StudyStatistics._(
      window: window,
      courses: allCourses,
      courseId: courseId,
      completedTasks: completed,
      totalTasks: total,
      overdueTasks: selectedTasks
          .where((task) => !task.isDeleted && task.isOverdueAt(now))
          .length,
      studiedMinutes: studied,
      plannedSessions: accepted.length,
      completedSessions: accepted.values
          .where((session) => session.status == SessionStatus.completed)
          .length,
      dailyMinutes: Map.unmodifiable(daily),
      byCourse: Map.unmodifiable(byCourse),
    );
  }

  final StatisticsWindow window;
  final List<Course> courses;
  final String? courseId;
  final int completedTasks;
  final int totalTasks;
  final int overdueTasks;
  final int studiedMinutes;
  final int plannedSessions;
  final int completedSessions;
  final Map<LocalDate, int> dailyMinutes;

  /// CourseProgress values contain all current eligible tasks and only logs
  /// in the activity window. All Courses is weighted by total task count.
  final Map<String, CourseProgress> byCourse;

  double? get completion =>
      totalTasks == 0 ? null : completedTasks / totalTasks;
  double? get overdueRate => totalTasks == 0 ? null : overdueTasks / totalTasks;
  double? get sessionCompletion =>
      plannedSessions == 0 ? null : completedSessions / plannedSessions;
  bool get isEmpty =>
      totalTasks == 0 && studiedMinutes == 0 && plannedSessions == 0;
}
