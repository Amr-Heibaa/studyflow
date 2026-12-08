import '../../../models/model_date_codec.dart';
import '../../../models/student_profile.dart';
import '../../../models/user_settings.dart';
import '../domain/auth_user.dart';

/// Default IANA zone written to a new profile until the device zone can be
/// read. No time-zone package is approved yet (ARCHITECTURE.md; SF-029 adds
/// `flutter_timezone`), and SF-010 lets the student change it. Approved as
/// D-035 (approves D-P13) in `docs/DECISIONS.md`.
const defaultStudentTimeZone = 'Africa/Cairo';

/// The three documents every account starts with (DATABASE_DESIGN.md):
/// `users/{uid}`, `settings/main` and `plannerState/current`. Nothing else is
/// created, so a new account has no courses, tasks, classes or sessions.
final class InitialAccountDocuments {
  InitialAccountDocuments({
    required AuthUser user,
    required String fullName,
    required DateTime now,
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) : profile = StudentProfile(
         uid: user.uid,
         fullName: fullName,
         email: user.email,
         timeZone: defaultStudentTimeZone,
         onboardingCompleted: false,
         createdAt: now,
         updatedAt: now,
       ).toMap(dateCodec: dateCodec),
       settings = UserSettings.defaults(updatedAt: now)
           .toMap(dateCodec: dateCodec),
       plannerState = const <String, Object?>{
         'planRevision': 0,
         'inputRevision': 0,
         'generatedFromInputRevision': 0,
         'horizonStart': null,
         'horizonEnd': null,
         'lastAcceptedAt': null,
       };

  final Map<String, Object?> profile;
  final Map<String, Object?> settings;
  final Map<String, Object?> plannerState;

  /// Name for the profile: the one typed at registration, else the name kept
  /// on the Firebase account, else the part of the email before `@` (only
  /// when repairing an account whose registration was interrupted).
  static String resolveFullName(AuthUser user, {String? registeredName}) {
    for (final candidate in [registeredName, user.displayName]) {
      final name = candidate?.trim();
      if (name != null && name.isNotEmpty) return name;
    }
    final local = user.email.split('@').first.trim();
    return local.isEmpty ? 'Student' : local;
  }
}
