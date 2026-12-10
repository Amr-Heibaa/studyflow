import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/firestore_date_codec.dart';
import '../../../core/utils/clock.dart';
import '../../../models/student_profile.dart';
import 'student_repository.dart';

/// [StudentRepository] backed by Firestore (SF-010).
///
/// Reads and updates `users/{uid}`, which account setup (SF-009) creates.
/// [updateProfile] writes only the fields a student can change (full name,
/// university, time zone, onboarding flag) plus `updatedAt`; `email` and
/// `createdAt` are never rewritten. A time-zone change moves every planned
/// day, so it increments `plannerState/current.inputRevision` in the same
/// transaction. The repository stamps `updatedAt` from its [Clock].
class FirebaseStudentRepository implements StudentRepository {
  FirebaseStudentRepository({
    required this._firestore,
    required this._uid,
    this._clock = const SystemClock(),
  });

  final FirebaseFirestore _firestore;
  final String _uid;
  final Clock _clock;

  DocumentReference<Map<String, dynamic>> get _userRef =>
      _firestore.collection('users').doc(_uid);

  DocumentReference<Map<String, dynamic>> get _plannerRef =>
      _userRef.collection('plannerState').doc('current');

  @override
  Stream<StudentProfile?> watchProfile() =>
      _userRef.snapshots().map((snapshot) {
        final data = snapshot.data();
        return data == null
            ? null
            : StudentProfile.fromMap(
                uid: _uid,
                map: data,
                dateCodec: firestoreDateCodec,
              );
      });

  @override
  Future<void> updateProfile(StudentProfile profile) {
    if (profile.uid != _uid) {
      throw ArgumentError.value(
        profile.uid,
        'profile.uid',
        'Only the signed-in student profile can be updated.',
      );
    }
    final now = _clock.now().toUtc();
    return _firestore.runTransaction((tx) async {
      final snapshot = await tx.get(_userRef);
      final data = snapshot.data();
      if (data == null) {
        throw StateError('Student profile does not exist.');
      }
      final previous = StudentProfile.fromMap(
        uid: _uid,
        map: data,
        dateCodec: firestoreDateCodec,
      );
      // Validates the edited fields against the stored ones (e.g. updatedAt
      // never before createdAt) before anything is written.
      final next = previous.copyWith(
        fullName: profile.fullName.trim(),
        university: _optional(profile.university),
        timeZone: profile.timeZone.trim(),
        onboardingCompleted: profile.onboardingCompleted,
        updatedAt: now.isBefore(previous.createdAt) ? previous.createdAt : now,
      );
      tx.update(_userRef, {
        'fullName': next.fullName,
        'university': next.university,
        'timeZone': next.timeZone,
        'onboardingCompleted': next.onboardingCompleted,
        'updatedAt': firestoreDateCodec.encode(next.updatedAt),
      });
      if (next.timeZone != previous.timeZone) {
        tx.update(_plannerRef, {'inputRevision': FieldValue.increment(1)});
      }
    });
  }

  static String? _optional(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
