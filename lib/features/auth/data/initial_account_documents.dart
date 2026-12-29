import '../../../models/model_date_codec.dart';
import '../../../models/student_profile.dart';
import '../../../models/user_settings.dart';
import '../domain/auth_user.dart';

const defaultStudentTimeZone = 'Africa/Cairo';

/// The data every new account starts with.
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

  /// Picks the name to save in the profile.
  static String resolveFullName(AuthUser user, {String? registeredName}) {
    for (final candidate in [registeredName, user.displayName]) {
      final name = candidate?.trim();
      if (name != null && name.isNotEmpty) return name;
    }
    final local = user.email.split('@').first.trim();
    return local.isEmpty ? 'Student' : local;
  }
}
