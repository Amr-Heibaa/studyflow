import '../../../models/course.dart';

/// Owner-scoped course persistence contract.
///
/// Implementations own authentication scoping, timestamp mapping, validation,
/// atomic revision updates and storage-specific failures. UI code consumes this
/// contract through Riverpod and never talks to Firestore directly.
abstract interface class CourseRepository {
  /// Watches courses ordered by name, then by stable document ID.
  Stream<List<Course>> watchCourses({bool includeArchived = false});

  Future<void> add(Course course);

  Future<void> update(Course course);

  Future<void> archive(String courseId);

  Future<void> restore(String courseId);
}
