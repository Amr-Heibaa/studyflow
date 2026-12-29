import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/firestore_date_codec.dart';
import '../../../core/utils/clock.dart';
import '../../../models/course.dart';
import '../../../models/model_validation_exception.dart';
import 'course_repository.dart';
import 'course_repository_failure.dart';

/// Firestore implementation scoped to one authenticated student's UID.
final class FirebaseCourseRepository implements CourseRepository {
  FirebaseCourseRepository(this._firestore, this._clock, {required String uid})
    : _uid = uid {
    if (uid.trim().isEmpty) {
      throw const CourseRepositoryFailure(CourseRepositoryError.signedOut);
    }
  }

  final FirebaseFirestore _firestore;
  final String _uid;
  final Clock _clock;

  DocumentReference<Map<String, dynamic>> get _userRef =>
      _firestore.collection('users').doc(_uid);

  CollectionReference<Map<String, dynamic>> get _coursesRef =>
      _userRef.collection('courses');

  DocumentReference<Map<String, dynamic>> get _plannerStateRef =>
      _userRef.collection('plannerState').doc('current');

  // Streams the owner's courses.
  @override
  Stream<List<Course>> watchCourses({bool includeArchived = false}) {
    Query<Map<String, dynamic>> query = _coursesRef;
    if (!includeArchived) {
      query = query.where('isArchived', isEqualTo: false);
    }
    query = query.orderBy('name');

    // Not an async* generator: a cancelled one keeps its Firestore listener
    // until the next event, so sign-out raised uncaught errors (SFP-46).
    return query
        .snapshots()
        .map((snapshot) {
          final courses =
              snapshot.docs
                  .map(
                    (document) => Course.fromMap(
                      id: document.id,
                      map: document.data(),
                      dateCodec: firestoreDateCodec,
                    ),
                  )
                  .toList()
                ..sort(_compareCourses);
          return List<Course>.unmodifiable(courses);
        })
        .transform(
          StreamTransformer.fromHandlers(
            // The first error ends the stream; closing also cancels the source.
            handleError: (error, stackTrace, sink) => sink
              ..addError(_mapWatchError(error), stackTrace)
              ..close(),
          ),
        );
  }

  // Creates a course if its ID is unused.
  @override
  Future<void> add(Course course) async {
    if (course.isArchived) {
      throw const CourseRepositoryFailure(CourseRepositoryError.invalidData);
    }
    final reference = _coursesRef.doc(course.id);
    try {
      await _firestore.runTransaction((transaction) async {
        final existing = await transaction.get(reference);
        if (existing.exists) {
          throw const CourseRepositoryFailure(
            CourseRepositoryError.alreadyExists,
          );
        }
        transaction.set(reference, course.toMap(dateCodec: firestoreDateCodec));
      });
    } on CourseRepositoryFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw _mapFirebaseFailure(error);
    }
  }

  // Updates course details and planning revision when needed.
  @override
  Future<void> update(Course course) async {
    final reference = _coursesRef.doc(course.id);
    try {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(reference);
        final current = _courseFromSnapshot(snapshot);
        final updated = Course(
          id: current.id,
          name: course.name,
          code: course.code,
          instructor: course.instructor,
          creditHours: course.creditHours,
          difficulty: course.difficulty,
          color: course.color,
          isArchived: current.isArchived,
          createdAt: current.createdAt,
          updatedAt: course.updatedAt,
          archivedAt: current.archivedAt,
        );
        if (current.difficulty != updated.difficulty) {
          await _requirePlannerState(transaction);
        }
        transaction.update(
          reference,
          updated.toMap(dateCodec: firestoreDateCodec),
        );
        if (current.difficulty != updated.difficulty) {
          _incrementInputRevision(transaction);
        }
      });
    } on CourseRepositoryFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw _mapFirebaseFailure(error);
    } on FormatException {
      throw const CourseRepositoryFailure(CourseRepositoryError.invalidData);
    } on ModelValidationException {
      throw const CourseRepositoryFailure(CourseRepositoryError.invalidData);
    }
  }

  // Archives the course.
  @override
  Future<void> archive(String courseId) => _setArchived(courseId, true);

  // Makes an archived course active again.
  @override
  Future<void> restore(String courseId) => _setArchived(courseId, false);

  // Updates archive status and revision together.
  Future<void> _setArchived(String courseId, bool archived) async {
    if (courseId.trim().isEmpty) {
      throw const CourseRepositoryFailure(CourseRepositoryError.invalidData);
    }
    final reference = _coursesRef.doc(courseId);
    try {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(reference);
        final current = _courseFromSnapshot(snapshot);
        if (current.isArchived == archived) return;
        await _requirePlannerState(transaction);

        final now = _clock.now().toUtc();
        transaction.update(reference, {
          'isArchived': archived,
          'archivedAt': archived ? Timestamp.fromDate(now) : null,
          'updatedAt': Timestamp.fromDate(now),
        });
        _incrementInputRevision(transaction);
      });
    } on CourseRepositoryFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw _mapFirebaseFailure(error);
    } on FormatException {
      throw const CourseRepositoryFailure(CourseRepositoryError.invalidData);
    } on ModelValidationException {
      throw const CourseRepositoryFailure(CourseRepositoryError.invalidData);
    }
  }

  // Decodes a Firestore course document.
  Course _courseFromSnapshot(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data();
    if (!snapshot.exists || data == null) {
      throw const CourseRepositoryFailure(CourseRepositoryError.notFound);
    }
    return Course.fromMap(
      id: snapshot.id,
      map: data,
      dateCodec: firestoreDateCodec,
    );
  }

  // Increments the planner's input revision.
  void _incrementInputRevision(Transaction transaction) {
    transaction.update(_plannerStateRef, {
      'inputRevision': FieldValue.increment(1),
    });
  }

  // Checks that planner state exists.
  Future<void> _requirePlannerState(Transaction transaction) async {
    final plannerState = await transaction.get(_plannerStateRef);
    if (!plannerState.exists) {
      throw const CourseRepositoryFailure(
        CourseRepositoryError.accountSetupIncomplete,
      );
    }
  }

  // Sorts courses by name and ID.
  static int _compareCourses(Course left, Course right) {
    final byName = left.name.compareTo(right.name);
    return byName != 0 ? byName : left.id.compareTo(right.id);
  }
}

Object _mapWatchError(Object error) => switch (error) {
  FirebaseException() => _mapFirebaseFailure(error),
  FormatException() || ModelValidationException() =>
    const CourseRepositoryFailure(CourseRepositoryError.invalidData),
  _ => error,
};

// Maps Firebase errors to course failures.
CourseRepositoryFailure _mapFirebaseFailure(FirebaseException error) {
  final code = switch (error.code) {
    'permission-denied' => CourseRepositoryError.permissionDenied,
    'unauthenticated' => CourseRepositoryError.signedOut,
    'not-found' => CourseRepositoryError.notFound,
    'already-exists' => CourseRepositoryError.alreadyExists,
    'unavailable' ||
    'deadline-exceeded' ||
    'network-request-failed' => CourseRepositoryError.unavailable,
    _ => CourseRepositoryError.unknown,
  };
  return CourseRepositoryFailure(code);
}
