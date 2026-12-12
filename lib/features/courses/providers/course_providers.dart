import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import '../../../models/course.dart';
import '../data/course_repository.dart';

/// The signed-in student's [CourseRepository].
///
/// Seam added by SF-010 so first-time setup can add courses through the
/// shared contract. SF-011 (SFP-15) replaces the body with the Firestore
/// implementation, keeping this name and location; until then saving
/// courses fails with a safe message. Watches [currentUidProvider], so it is
/// rebuilt for another account. Tests override it with a fake.
final courseRepositoryProvider = Provider<CourseRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) {
    throw StateError('Courses need a signed-in student.');
  }
  throw UnimplementedError(
    'The course repository arrives with SF-011 (SFP-15).',
  );
});

/// The student's active (not archived) courses, ordered by name. Used by
/// first-time setup (S04) and the class form (S14).
final activeCoursesProvider = StreamProvider<List<Course>>(
  (ref) => ref.watch(courseRepositoryProvider).watchCourses(),
);
