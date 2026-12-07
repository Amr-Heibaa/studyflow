import '../../../models/student_profile.dart';

/// Owner-scoped student profile persistence contract.
///
/// Authentication creates the profile document. Implementations own UID
/// scoping, timestamp mapping, validation and storage-specific failures.
abstract interface class StudentRepository {
  /// Watches the owner profile, emitting null while no profile document exists.
  Stream<StudentProfile?> watchProfile();

  Future<void> updateProfile(StudentProfile profile);
}
