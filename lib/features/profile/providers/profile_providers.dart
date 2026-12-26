import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../../../core/utils/account_data.dart';
import '../../../models/student_profile.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/firebase_student_repository.dart';
import '../data/student_repository.dart';

/// The signed-in student's [StudentRepository] (SF-010). Watches
/// [currentUidProvider], so it is rebuilt for another account (SF-009 rule).
/// Tests override it with a fake.
final studentRepositoryProvider = Provider<StudentRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) {
    throw StateError('The profile needs a signed-in student.');
  }
  return FirebaseStudentRepository(
    firestore: ref.watch(firestoreProvider),
    uid: uid,
  );
});

/// One account's profile stream (SFP-48). Invalidate it to retry a read.
final studentProfileOf = StreamProvider.autoDispose
    .family<StudentProfile?, StudentRepository>(
      (ref, repository) => repository.watchProfile(),
    );

/// The signed-in student's profile; null while the document does not exist.
final studentProfileProvider =
    Provider.autoDispose<AsyncValue<StudentProfile?>>(
      (ref) => watchAccountData(
        ref,
        studentRepositoryProvider,
        studentProfileOf.call,
      ),
    );

/// Saves profile edits from S24 (SF-010). Holds the last save's
/// state so screens can show progress and a safe error.
final profileControllerProvider =
    NotifierProvider.autoDispose<ProfileController, AsyncValue<void>>(
      ProfileController.new,
    );

/// Safe message for a failed profile save.
const profileErrorMessage =
    'Could not save your profile. Check your connection and try again.';

class ProfileController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() {
    ref.watch(currentUidProvider);
    return const AsyncData(null);
  }

  /// Saves name, university (blank = not set) and time zone on top of the
  /// latest stored profile. Returns whether the save succeeded.
  Future<bool> save({
    required String fullName,
    required String? university,
    required String timeZone,
  }) => _update(
    (profile) => profile.copyWith(
      fullName: fullName.trim(),
      university: _optional(university),
      timeZone: timeZone.trim(),
    ),
  );

  Future<bool> _update(
    StudentProfile Function(StudentProfile current) change,
  ) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    final ref = this.ref; // Unmounted once the account changes.
    try {
      final repository = ref.read(studentRepositoryProvider);
      final current = await readAccountData(
        ref,
        studentProfileOf(repository).future,
      );
      if (current == null) {
        throw StateError('Student profile does not exist.');
      }
      await repository.updateProfile(change(current));
      if (!ref.mounted) return true;
      state = const AsyncData(null);
      return true;
    } catch (error, stack) {
      if (ref.mounted) state = AsyncError(error, stack);
      return false;
    }
  }

  static String? _optional(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
