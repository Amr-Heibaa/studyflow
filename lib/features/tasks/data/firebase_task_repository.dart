import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/firestore_date_codec.dart';
import '../../../core/utils/clock.dart';
import '../../../models/academic_enums.dart';
import '../../../models/academic_task.dart';
import '../../../models/course.dart';
import '../../../models/model_validation_exception.dart';
import 'task_repository.dart';
import 'task_repository_failure.dart';

/// Firestore implementation scoped to one authenticated student's UID.
final class FirebaseTaskRepository implements TaskRepository {
  FirebaseTaskRepository(this._firestore, this._clock, {required String uid})
    : _uid = uid {
    if (uid.trim().isEmpty) {
      throw const TaskRepositoryFailure(TaskRepositoryError.signedOut);
    }
  }

  final FirebaseFirestore _firestore;
  final Clock _clock;
  final String _uid;

  DocumentReference<Map<String, dynamic>> get _userRef =>
      _firestore.collection('users').doc(_uid);

  CollectionReference<Map<String, dynamic>> get _tasksRef =>
      _userRef.collection('tasks');

  CollectionReference<Map<String, dynamic>> get _coursesRef =>
      _userRef.collection('courses');

  DocumentReference<Map<String, dynamic>> get _plannerStateRef =>
      _userRef.collection('plannerState').doc('current');

  // Streams the owner's tasks.
  @override
  Stream<List<AcademicTask>> watchTasks({bool includeDeleted = false}) {
    Query<Map<String, dynamic>> query = _tasksRef;
    if (!includeDeleted) {
      query = query.where('deletedAt', isNull: true);
    }
    query = query.orderBy('deadline');

    // Not an async* generator: a cancelled one keeps its Firestore listener
    // until the next event, so sign-out raised uncaught errors (SFP-46).
    return query
        .snapshots()
        .map((snapshot) {
          final tasks =
              snapshot.docs
                  .map(
                    (document) => AcademicTask.fromMap(
                      id: document.id,
                      map: document.data(),
                      dateCodec: firestoreDateCodec,
                    ),
                  )
                  .toList()
                ..sort(_compareTasks);
          return List<AcademicTask>.unmodifiable(tasks);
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

  // Creates a task and updates the planning revision atomically.
  @override
  Future<void> add(AcademicTask task) async {
    if (task.id.trim().isEmpty ||
        task.courseId.trim().isEmpty ||
        task.isDeleted ||
        task.status == AcademicTaskStatus.completed ||
        task.completedAt != null) {
      throw const TaskRepositoryFailure(TaskRepositoryError.invalidData);
    }

    final taskRef = _tasksRef.doc(task.id);
    final courseRef = _coursesRef.doc(task.courseId);
    try {
      await _firestore.runTransaction((transaction) async {
        final taskSnapshot = await transaction.get(taskRef);
        final courseSnapshot = await transaction.get(courseRef);
        final plannerSnapshot = await transaction.get(_plannerStateRef);
        if (taskSnapshot.exists) {
          throw const TaskRepositoryFailure(TaskRepositoryError.alreadyExists);
        }
        _requireActiveCourse(courseSnapshot);
        _requirePlannerState(plannerSnapshot);

        transaction.set(taskRef, task.toMap(dateCodec: firestoreDateCodec));
        _incrementInputRevision(transaction);
      });
    } on TaskRepositoryFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw _mapFirebaseFailure(error);
    } on FormatException {
      throw const TaskRepositoryFailure(TaskRepositoryError.invalidData);
    } on ModelValidationException {
      throw const TaskRepositoryFailure(TaskRepositoryError.invalidData);
    }
  }

  // Updates a task while preserving study progress.
  @override
  Future<void> update(AcademicTask task) async {
    if (task.id.trim().isEmpty || task.courseId.trim().isEmpty) {
      throw const TaskRepositoryFailure(TaskRepositoryError.invalidData);
    }
    final taskRef = _tasksRef.doc(task.id);
    final courseRef = _coursesRef.doc(task.courseId);
    try {
      await _firestore.runTransaction((transaction) async {
        final taskSnapshot = await transaction.get(taskRef);
        final courseSnapshot = await transaction.get(courseRef);
        final plannerSnapshot = await transaction.get(_plannerStateRef);
        final current = _taskFromSnapshot(taskSnapshot);
        if (current.isDeleted) {
          throw const TaskRepositoryFailure(TaskRepositoryError.deletedTask);
        }
        _requireActiveCourse(courseSnapshot);
        _requirePlannerState(plannerSnapshot);

        if (current.status != AcademicTaskStatus.completed &&
            task.status == AcademicTaskStatus.completed) {
          throw const TaskRepositoryFailure(TaskRepositoryError.invalidData);
        }
        final remainingMinutes = current.status == AcademicTaskStatus.completed
            ? 0
            : _remainingAfterEstimateEdit(current, task.estimatedMinutes);
        final updated = AcademicTask(
          id: current.id,
          courseId: task.courseId,
          title: task.title,
          description: task.description,
          type: task.type,
          deadline: task.deadline,
          priority: task.priority,
          estimatedMinutes: task.estimatedMinutes,
          remainingMinutes: remainingMinutes,
          status: current.status == AcademicTaskStatus.completed
              ? AcademicTaskStatus.completed
              : task.status,
          source: current.source,
          createdAt: current.createdAt,
          updatedAt: _clock.now().toUtc(),
          completedAt: current.completedAt,
          deletedAt: null,
        );

        transaction.update(
          taskRef,
          updated.toMap(dateCodec: firestoreDateCodec),
        );
        _incrementInputRevision(transaction);
      });
    } on TaskRepositoryFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw _mapFirebaseFailure(error);
    } on FormatException {
      throw const TaskRepositoryFailure(TaskRepositoryError.invalidData);
    } on ModelValidationException {
      throw const TaskRepositoryFailure(TaskRepositoryError.invalidData);
    }
  }

  // Soft-deletes the task.
  @override
  Future<void> delete(String taskId) =>
      _mutateLifecycle(taskId, operation: _TaskLifecycleOperation.delete);

  // Marks the task as completed.
  @override
  Future<void> complete(String taskId) =>
      _mutateLifecycle(taskId, operation: _TaskLifecycleOperation.complete);

  // Applies a task lifecycle change in one transaction.
  Future<void> _mutateLifecycle(
    String taskId, {
    required _TaskLifecycleOperation operation,
  }) async {
    if (taskId.trim().isEmpty) {
      throw const TaskRepositoryFailure(TaskRepositoryError.invalidData);
    }
    final taskRef = _tasksRef.doc(taskId);
    try {
      await _firestore.runTransaction((transaction) async {
        final taskSnapshot = await transaction.get(taskRef);
        final plannerSnapshot = await transaction.get(_plannerStateRef);
        final current = _taskFromSnapshot(taskSnapshot);

        if (operation == _TaskLifecycleOperation.delete && current.isDeleted) {
          return;
        }
        if (operation == _TaskLifecycleOperation.complete) {
          if (current.isDeleted) {
            throw const TaskRepositoryFailure(TaskRepositoryError.deletedTask);
          }
          if (current.status == AcademicTaskStatus.completed) return;
        }
        _requirePlannerState(plannerSnapshot);

        final now = _clock.now().toUtc();
        transaction.update(taskRef, switch (operation) {
          _TaskLifecycleOperation.delete => {
            'deletedAt': Timestamp.fromDate(now),
            'updatedAt': Timestamp.fromDate(now),
          },
          _TaskLifecycleOperation.complete => {
            'status': AcademicTaskStatus.completed.name,
            'completedAt': Timestamp.fromDate(now),
            'remainingMinutes': 0,
            'updatedAt': Timestamp.fromDate(now),
          },
        });
        _incrementInputRevision(transaction);
      });
    } on TaskRepositoryFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw _mapFirebaseFailure(error);
    } on FormatException {
      throw const TaskRepositoryFailure(TaskRepositoryError.invalidData);
    } on ModelValidationException {
      throw const TaskRepositoryFailure(TaskRepositoryError.invalidData);
    }
  }

  // Decodes a Firestore task document.
  AcademicTask _taskFromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data();
    if (!snapshot.exists || data == null) {
      throw const TaskRepositoryFailure(TaskRepositoryError.notFound);
    }
    return AcademicTask.fromMap(
      id: snapshot.id,
      map: data,
      dateCodec: firestoreDateCodec,
    );
  }

  // Checks that the selected course is active.
  void _requireActiveCourse(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data();
    if (!snapshot.exists || data == null) {
      throw const TaskRepositoryFailure(TaskRepositoryError.inactiveCourse);
    }
    final course = Course.fromMap(
      id: snapshot.id,
      map: data,
      dateCodec: firestoreDateCodec,
    );
    if (course.isArchived) {
      throw const TaskRepositoryFailure(TaskRepositoryError.inactiveCourse);
    }
  }

  // Checks that planner state exists.
  void _requirePlannerState(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    if (!snapshot.exists) {
      throw const TaskRepositoryFailure(
        TaskRepositoryError.accountSetupIncomplete,
      );
    }
  }

  // Increments the planner's input revision.
  void _incrementInputRevision(Transaction transaction) {
    transaction.update(_plannerStateRef, {
      'inputRevision': FieldValue.increment(1),
    });
  }

  // Sorts tasks by deadline and ID.
  static int _compareTasks(AcademicTask left, AcademicTask right) {
    final byDeadline = left.deadline.compareTo(right.deadline);
    return byDeadline != 0 ? byDeadline : left.id.compareTo(right.id);
  }

  /// Uses persisted study progress, not potentially stale form values (D-036).
  static int _remainingAfterEstimateEdit(
    AcademicTask current,
    int newEstimatedMinutes,
  ) {
    if (newEstimatedMinutes == current.estimatedMinutes) {
      return current.remainingMinutes;
    }
    final spentMinutes = current.estimatedMinutes - current.remainingMinutes;
    return math.max(0, newEstimatedMinutes - spentMinutes);
  }
}

enum _TaskLifecycleOperation { delete, complete }

Object _mapWatchError(Object error) => switch (error) {
  FirebaseException() => _mapFirebaseFailure(error),
  FormatException() || ModelValidationException() =>
    const TaskRepositoryFailure(TaskRepositoryError.invalidData),
  _ => error,
};

// Maps Firebase errors to task failures.
TaskRepositoryFailure _mapFirebaseFailure(FirebaseException error) {
  final code = switch (error.code) {
    'permission-denied' => TaskRepositoryError.permissionDenied,
    'unauthenticated' => TaskRepositoryError.signedOut,
    'not-found' => TaskRepositoryError.notFound,
    'already-exists' => TaskRepositoryError.alreadyExists,
    'unavailable' ||
    'deadline-exceeded' ||
    'network-request-failed' => TaskRepositoryError.unavailable,
    _ => TaskRepositoryError.unknown,
  };
  return TaskRepositoryFailure(code);
}
