import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/account_data.dart';
import '../../../models/academic_task.dart';
import '../../../models/course.dart';
import '../../../models/timetable_class.dart';
import '../../calendar/providers/calendar_providers.dart';
import '../../calendar/providers/timetable_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../../statistics/domain/course_progress.dart';
import '../../study_tracking/providers/study_tracking_providers.dart';
import '../../tasks/providers/task_providers.dart';
import 'course_providers.dart';

/// The data shown in the course details screen.
typedef CourseDetails = ({
  Course course,
  List<AcademicTask> tasks,
  List<TimetableClass> classes,
  CourseProgress progress,
  String timeZoneId,
});

/// Null when the course does not exist.
final courseDetailsProvider = Provider.autoDispose
    .family<AsyncValue<CourseDetails?>, String>((ref, courseId) {
      // Read all the data. The screen updates when it changes.
      final courses = ref.watch(taskCoursesProvider);
      final tasks = ref.watch(tasksProvider);
      final classes = ref.watch(timetableClassesProvider);
      final logs = ref.watch(studyLogsProvider);
      final zone = ref.watch(calendarTimeZoneProvider);
      return combineAccountData([courses, tasks, classes, logs, zone], () {
        // Find the course, then take its tasks, classes and progress.
        for (final course in courses.requireValue) {
          if (course.id != courseId) continue;
          return (
            course: course,
            tasks: [
              for (final task in tasks.requireValue)
                if (task.courseId == courseId) task,
            ],
            classes: [
              for (final c in classes.requireValue)
                if (c.courseId == courseId) c,
            ],
            progress: CourseProgress.of(
              courseId,
              tasks: tasks.requireValue,
              logs: logs.requireValue,
            ),
            timeZoneId: zone.requireValue,
          );
        }
        // The course was not found.
        return null;
      });
    });

/// Loads the course details again.
void retryCourseDetails(WidgetRef ref) {
  ref.invalidate(allCoursesOf);
  ref.invalidate(tasksOf);
  ref.invalidate(timetableClassesOf);
  ref.invalidate(studyLogsOf);
  ref.invalidate(studentProfileOf);
}
