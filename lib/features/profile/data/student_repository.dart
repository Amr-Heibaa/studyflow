import '../../../models/student_profile.dart';

/// Defines owner-scoped student profile operations.
abstract interface class StudentRepository {
  /// Watches the owner profile, emitting null while no profile document exists.
  Stream<StudentProfile?> watchProfile();

  // Saves changes to the student's profile.
  Future<void> updateProfile(StudentProfile profile);
}
