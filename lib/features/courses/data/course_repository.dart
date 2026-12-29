import '../../../models/course.dart';

/// Defines owner-scoped course operations.
abstract interface class CourseRepository {
  /// Watches courses ordered by name, then by stable document ID.
  Stream<List<Course>> watchCourses({bool includeArchived = false});

  // Adds a new course.
  Future<void> add(Course course);

  // Updates an existing course.
  Future<void> update(Course course);

  // Archives a course without deleting its history.
  Future<void> archive(String courseId);

  // Restores an archived course.
  Future<void> restore(String courseId);
}
