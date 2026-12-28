import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../../../core/utils/account_data.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/time_zone_converter.dart';
import '../../../models/availability_override.dart';
import '../../../models/local_date.dart';
import '../../../models/study_availability.dart';
import '../../auth/data/initial_account_documents.dart';
import '../../auth/providers/auth_providers.dart';
import '../../planner/data/planner_profile_time.dart' show profileDayBoundary;
import '../data/availability_repository.dart';
import '../data/firebase_availability_repository.dart';
import '../domain/calendar_events.dart' show todayIn;
import 'calendar_providers.dart' show calendarTimeZoneProvider;

/// Time source for calendar features. Tests override it with a [FixedClock].
final calendarClockProvider = Provider<Clock>((ref) => const SystemClock());

/// Today's date on the student's clock (D-029, D-037), never the phone's zone.
///
/// Moves on at the student's midnight. A sleeping phone runs no timer, so S13
/// also reads it again when the app is resumed. The default zone stands in for
/// one that is not loaded or not known; S13 reports an unknown one itself.
final calendarTodayProvider = Provider.autoDispose<LocalDate>((ref) {
  final now = ref.watch(calendarClockProvider).now();
  var zone =
      ref.watch(calendarTimeZoneProvider).value ?? defaultStudentTimeZone;
  LocalDate today;
  try {
    today = todayIn(now, zone);
  } on InvalidTimeZoneException {
    zone = defaultStudentTimeZone;
    today = todayIn(now, zone);
  }
  final midnight = profileDayBoundary(today.addDays(1), zone);
  final timer = Timer(midnight.difference(now), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return today;
});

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

/// One account's weekly schedule (SFP-48). Invalidate it to retry a read.
final weeklyAvailabilityOf = StreamProvider.autoDispose
    .family<StudyAvailability, AvailabilityRepository>(
      (ref, repository) => repository.watchAvailability(),
    );

/// The weekly schedule (empty for a new account).
final weeklyAvailabilityProvider =
    Provider.autoDispose<AsyncValue<StudyAvailability>>(
      (ref) => watchAccountData(
        ref,
        availabilityRepositoryProvider,
        weeklyAvailabilityOf.call,
      ),
    );

/// One account's date changes with `from <= date < until`.
typedef OverridesQuery = ({
  AvailabilityRepository repository,
  LocalDate from,
  LocalDate until,
});

/// One account's date changes (SFP-48), shared by the availability screen,
/// the calendar and the planner. Invalidate it to retry a read.
final availabilityOverridesOf = StreamProvider.autoDispose
    .family<List<AvailabilityOverride>, OverridesQuery>(
      (ref, query) =>
          query.repository.watchOverrides(from: query.from, until: query.until),
    );

/// The signed-in student's date changes with `from <= date < until`.
AsyncValue<List<AvailabilityOverride>> watchAccountOverrides(
  Ref ref, {
  required LocalDate from,
  required LocalDate until,
}) => watchAccountData(
  ref,
  availabilityRepositoryProvider,
  (repository) => availabilityOverridesOf((
    repository: repository,
    from: from,
    until: until,
  )),
);

/// Overrides from today up to [overrideWindowDays] ahead, ordered by date.
/// Past overrides are kept in Firestore but no longer shown.
final upcomingOverridesProvider =
    Provider.autoDispose<AsyncValue<List<AvailabilityOverride>>>((ref) {
      final today = ref.watch(calendarTodayProvider);
      return watchAccountOverrides(
        ref,
        from: today,
        until: today.addDays(overrideWindowDays),
      );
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
  AsyncValue<void> build() {
    ref.watch(currentUidProvider);
    return const AsyncData(null);
  }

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
    final ref = this.ref; // Unmounted once the account changes.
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
