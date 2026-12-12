import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/firestore_date_codec.dart';
import '../../../core/utils/clock.dart';
import '../../../models/timetable_class.dart';
import '../domain/timetable.dart';
import 'class_repository.dart';

/// [ClassRepository] backed by Firestore (SF-014): `users/{uid}/classes`.
///
/// Every add, update or delete increments
/// `plannerState/current.inputRevision` in the same atomic write (D-029 f).
/// Add and update use a batch (it still queues offline); delete uses a
/// transaction, so deleting a missing class changes nothing. The repository
/// stamps `createdAt` (add) and `updatedAt` from its [Clock]. Conflicts
/// between classes are checked before saving (`findClassConflict`), because
/// a Firestore client transaction cannot run the query they need.
class FirebaseClassRepository implements ClassRepository {
  FirebaseClassRepository({
    required this._firestore,
    required this._uid,
    this._clock = const SystemClock(),
  });

  final FirebaseFirestore _firestore;
  final String _uid;
  final Clock _clock;

  static Map<String, Object> get _bumpInputRevision => {
    'inputRevision': FieldValue.increment(1),
  };

  DocumentReference<Map<String, dynamic>> get _userRef =>
      _firestore.collection('users').doc(_uid);

  CollectionReference<Map<String, dynamic>> get _classesRef =>
      _userRef.collection('classes');

  DocumentReference<Map<String, dynamic>> get _plannerRef =>
      _userRef.collection('plannerState').doc('current');

  @override
  Stream<List<TimetableClass>> watchClasses() =>
      _classesRef.snapshots().map((snapshot) {
        final classes = [
          for (final doc in snapshot.docs)
            TimetableClass.fromMap(
              id: doc.id,
              map: doc.data(),
              dateCodec: firestoreDateCodec,
            ),
        ];
        // Sorted here: ordering by two fields would need a composite index.
        return List<TimetableClass>.unmodifiable(classes..sort(compareClasses));
      });

  @override
  Future<void> add(TimetableClass timetableClass) {
    final now = _clock.now().toUtc();
    final stamped = timetableClass.copyWith(createdAt: now, updatedAt: now);
    return (_firestore.batch()
          ..set(
            _classesRef.doc(stamped.id),
            stamped.toMap(dateCodec: firestoreDateCodec),
          )
          ..update(_plannerRef, _bumpInputRevision))
        .commit();
  }

  @override
  Future<void> update(TimetableClass timetableClass) {
    final now = _clock.now().toUtc();
    final stamped = timetableClass.copyWith(
      updatedAt: now.isBefore(timetableClass.createdAt)
          ? timetableClass.createdAt
          : now,
    );
    // `update` fails for a class that no longer exists, and createdAt is
    // never rewritten.
    final fields = stamped.toMap(dateCodec: firestoreDateCodec)
      ..remove('createdAt');
    return (_firestore.batch()
          ..update(_classesRef.doc(stamped.id), fields)
          ..update(_plannerRef, _bumpInputRevision))
        .commit();
  }

  @override
  Future<void> delete(String classId) {
    final ref = _classesRef.doc(classId);
    return _firestore.runTransaction((tx) async {
      final existing = await tx.get(ref);
      if (!existing.exists) return;
      tx
        ..delete(ref)
        ..update(_plannerRef, _bumpInputRevision);
    });
  }
}
