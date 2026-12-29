import 'model_date_codec.dart';
import 'model_parsing.dart';
import 'model_validation_exception.dart';

const _unset = Object();

/// Authenticated student's profile stored at `users/{uid}`.
final class StudentProfile {
  // Creates a validated student profile.
  factory StudentProfile({
    required String uid,
    required String fullName,
    required String email,
    String? university,
    required String timeZone,
    required bool onboardingCompleted,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) {
    final errors = validateFields(
      uid: uid,
      fullName: fullName,
      email: email,
      university: university,
      timeZone: timeZone,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
    if (errors.isNotEmpty) {
      throw ModelValidationException(
        'StudentProfile',
        List.unmodifiable(errors),
      );
    }
    return StudentProfile._(
      uid: uid,
      fullName: fullName,
      email: email,
      university: university,
      timeZone: timeZone,
      onboardingCompleted: onboardingCompleted,
      createdAt: createdAt.toUtc(),
      updatedAt: updatedAt.toUtc(),
    );
  }

  const StudentProfile._({
    required this.uid,
    required this.fullName,
    required this.email,
    required this.university,
    required this.timeZone,
    required this.onboardingCompleted,
    required this.createdAt,
    required this.updatedAt,
  });

  // Reads a profile from stored fields.
  factory StudentProfile.fromMap({
    required String uid,
    required Map<String, Object?> map,
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) => StudentProfile(
    uid: uid,
    fullName: readString(map, 'fullName'),
    email: readString(map, 'email'),
    university: readOptionalString(map, 'university'),
    timeZone: readString(map, 'timeZone'),
    onboardingCompleted: readBool(map, 'onboardingCompleted'),
    createdAt: readDateTime(map, 'createdAt', dateCodec),
    updatedAt: readDateTime(map, 'updatedAt', dateCodec),
  );

  final String uid;
  final String fullName;
  final String email;
  final String? university;
  final String timeZone;
  final bool onboardingCompleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Checks the profile fields.
  static List<String> validateFields({
    required String uid,
    required String fullName,
    required String email,
    String? university,
    required String timeZone,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) {
    final errors = <String>[];
    if (uid.trim().isEmpty) errors.add('uid is required');
    if (fullName.trim().isEmpty) errors.add('fullName is required');
    if (email.trim().isEmpty) errors.add('email is required');
    if (university != null && university.trim().isEmpty) {
      errors.add('university must be null or non-empty');
    }
    if (timeZone.trim().isEmpty) errors.add('timeZone is required');
    if (updatedAt.isBefore(createdAt)) {
      errors.add('updatedAt cannot be before createdAt');
    }
    return errors;
  }

  // Converts the profile to storage fields.
  Map<String, Object?> toMap({
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) {
    final map = <String, Object?>{
      'fullName': fullName,
      'email': email,
      'university': university,
      'timeZone': timeZone,
      'onboardingCompleted': onboardingCompleted,
      'createdAt': dateCodec.encode(createdAt),
      'updatedAt': dateCodec.encode(updatedAt),
    };
    return map;
  }

  // Creates an updated copy of the profile.
  StudentProfile copyWith({
    String? uid,
    String? fullName,
    String? email,
    Object? university = _unset,
    String? timeZone,
    bool? onboardingCompleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => StudentProfile(
    uid: uid ?? this.uid,
    fullName: fullName ?? this.fullName,
    email: email ?? this.email,
    university: identical(university, _unset)
        ? this.university
        : university as String?,
    timeZone: timeZone ?? this.timeZone,
    onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StudentProfile &&
          uid == other.uid &&
          fullName == other.fullName &&
          email == other.email &&
          university == other.university &&
          timeZone == other.timeZone &&
          onboardingCompleted == other.onboardingCompleted &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(
    uid,
    fullName,
    email,
    university,
    timeZone,
    onboardingCompleted,
    createdAt,
    updatedAt,
  );
}
