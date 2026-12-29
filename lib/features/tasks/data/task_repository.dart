import '../../../models/academic_task.dart';

/// Defines owner-scoped task operations and soft deletion.
abstract interface class TaskRepository {
  /// Watches tasks ordered by deadline, then by stable document ID.
  Stream<List<AcademicTask>> watchTasks({bool includeDeleted = false});

  // Adds a new task.
  Future<void> add(AcademicTask task);

  // Updates an existing task.
  Future<void> update(AcademicTask task);

  // Soft-deletes a task without losing its history.
  Future<void> delete(String taskId);

  // Marks a task as completed.
  Future<void> complete(String taskId);
}
