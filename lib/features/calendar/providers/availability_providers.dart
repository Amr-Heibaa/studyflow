import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../../../core/utils/clock.dart';
import '../../../models/availability_override.dart';
import '../../../models/local_date.dart';
import '../../../models/study_availability.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/availability_repository.dart';
import '../data/firebase_availability_repository.dart';

/// Time source for calendar features. Tests override it with a [FixedClock].
final calendarClockProvider = Provider<Clock>((ref) => const SystemClock());

/// Today's date on the device's local calendar (read when first watched).
final calendarTodayProvider = Provider<LocalDate>(
  (ref) =>
      LocalDate.fromDateTime(ref.watch(calendarClockProvider).now().toLocal()),
);

/// How many days ahead (from today) the student can add date overrides.
const overrideWindowDays = 90;

/// The signed-in student's [AvailabilityRepository]. Watches
/// [currentUidProvider], so it is rebuilt for another account (SF-009 rule).
/// Tests override it with a fake.
final availabilityRepositoryProvider = Provider<AvailabilityRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) {
    throw StateError('Availability needs a signed-in student.');
  }
  return FirebaseAvailabilityRepository(
    firestore: ref.watch(firestoreProvider),
    uid: uid,
    clock: ref.watch(calendarClockProvider),
  );
});

/// The weekly schedule (empty for a new account).
final weeklyAvailabilityProvider = StreamProvider<StudyAvailability>(
  (ref) => ref.watch(availabilityRepositoryProvider).watchAvailability(),
);

/// Overrides from today up to [overrideWindowDays] ahead, ordered by date.
/// Past overrides are kept in Firestore but no longer shown.
final upcomingOverridesProvider = StreamProvider<List<AvailabilityOverride>>((
  ref,
) {
  final today = ref.watch(calendarTodayProvider);
  return ref
      .watch(availabilityRepositoryProvider)
      .watchOverrides(from: today, until: today.addDays(overrideWindowDays));
});

/// Saves from the availability screen (S15). State is `AsyncLoading` while a
/// write runs and `AsyncError` (safe message via [availabilityErrorMessage])
/// when it fails. Each method returns whether the write succeeded.
final availabilityControllerProvider =
    NotifierProvider.autoDispose<AvailabilityController, AsyncValue<void>>(
      AvailabilityController.new,
    );

class AvailabilityController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  AvailabilityRepository get _repository =>
      ref.read(availabilityRepositoryProvider);

  Future<bool> saveWeekly(StudyAvailability availability) =>
      _run(() => _repository.updateWeekly(availability));

  Future<bool> saveOverride(AvailabilityOverride override) =>
      _run(() => _repository.saveOverride(override));

  Future<bool> deleteOverride(LocalDate localDate) =>
      _run(() => _repository.deleteOverride(localDate));

  Future<bool> _run(Future<void> Function() action) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    try {
      await action();
      if (ref.mounted) state = const AsyncData(null);
      return true;
    } on Exception catch (e, st) {
      if (ref.mounted) state = AsyncError(e, st);
      return false;
    }
  }
}

/// Student-facing message for a failed availability write. Raw storage
/// errors are never shown.
const availabilityErrorMessage =
    'Could not save your availability. Check your connection and try again.';
