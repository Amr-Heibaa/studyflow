import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/firestore_date_codec.dart';
import '../../../core/utils/clock.dart';
import '../../../models/availability_override.dart';
import '../../../models/local_date.dart';
import '../../../models/study_availability.dart';
import 'availability_repository.dart';

/// [AvailabilityRepository] backed by Firestore (SF-015).
///
/// Scoped to one student: every path is under `users/{uid}`. Each write is
/// planning-affecting, so it increments `plannerState/current.inputRevision`
/// in the same atomic batch or transaction (DATABASE_DESIGN.md). The
/// repository stamps `updatedAt` from its [Clock]; the caller's value is
/// ignored.
class FirebaseAvailabilityRepository implements AvailabilityRepository {
  FirebaseAvailabilityRepository({
    required this._firestore,
    required this._uid,
    this._clock = const SystemClock(),
  });

  final FirebaseFirestore _firestore;
  final String _uid;
  final Clock _clock;

  /// `updatedAt` reported for a schedule that was never saved.
  static final neverSaved = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  DocumentReference<Map<String, dynamic>> get _userRef =>
      _firestore.collection('users').doc(_uid);

  DocumentReference<Map<String, dynamic>> get _weeklyRef =>
      _userRef.collection('availability').doc('weekly');

  CollectionReference<Map<String, dynamic>> get _overridesRef =>
      _userRef.collection('availabilityOverrides');

  DocumentReference<Map<String, dynamic>> get _plannerRef =>
      _userRef.collection('plannerState').doc('current');

  static Map<String, Object> get _bumpInputRevision => {
    'inputRevision': FieldValue.increment(1),
  };

  @override
  Stream<StudyAvailability> watchAvailability() => _weeklyRef.snapshots().map((
    snapshot,
  ) {
    final data = snapshot.data();
    return data == null
        ? StudyAvailability.empty(updatedAt: neverSaved)
        : StudyAvailability.fromMap(map: data, dateCodec: firestoreDateCodec);
  });

  @override
  Stream<List<AvailabilityOverride>> watchOverrides({
    required LocalDate from,
    required LocalDate until,
  }) {
    if (!from.isBefore(until)) return Stream.value(const []);
    // `localDate` is the ISO string (also the document ID), so string order
    // is date order. A single-field range query needs no composite index.
    return _overridesRef
        .where('localDate', isGreaterThanOrEqualTo: from.toIsoString())
        .where('localDate', isLessThan: until.toIsoString())
        .orderBy('localDate')
        .snapshots()
        .map(
          (query) => List.unmodifiable([
            for (final doc in query.docs)
              AvailabilityOverride.fromMap(
                id: doc.id,
                map: doc.data(),
                dateCodec: firestoreDateCodec,
              ),
          ]),
        );
  }

  @override
  Future<void> updateWeekly(StudyAvailability availability) {
    final stamped = availability.copyWith(updatedAt: _now());
    // A batch (not a transaction) still commits atomically, and it is queued
    // while offline instead of failing.
    final batch = _firestore.batch()
      ..set(_weeklyRef, stamped.toMap(dateCodec: firestoreDateCodec))
      ..update(_plannerRef, _bumpInputRevision);
    return batch.commit();
  }

  @override
  Future<void> saveOverride(AvailabilityOverride override) {
    final stamped = override.copyWith(updatedAt: _now());
    final batch = _firestore.batch()
      // Full replace (no merge) so a removed slot never survives.
      ..set(
        _overridesRef.doc(stamped.id),
        stamped.toMap(dateCodec: firestoreDateCodec),
      )
      ..update(_plannerRef, _bumpInputRevision);
    return batch.commit();
  }

  @override
  Future<void> deleteOverride(LocalDate localDate) {
    final ref = _overridesRef.doc(localDate.toIsoString());
    // A transaction, so a missing override changes nothing (no revision bump).
    return _firestore.runTransaction((tx) async {
      final existing = await tx.get(ref);
      if (!existing.exists) return;
      tx
        ..delete(ref)
        ..update(_plannerRef, _bumpInputRevision);
    });
  }

  DateTime _now() => _clock.now().toUtc();
}
