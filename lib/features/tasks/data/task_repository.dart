import '../../../models/academic_task.dart';

/// Owner-scoped academic task persistence contract.
///
/// Implementations own authentication scoping, timestamp mapping, validation,
/// transactions and `inputRevision` updates. [delete] is always a soft delete;
/// task and study history must remain stored.
abstract interface class TaskRepository {
  /// Watches tasks ordered by deadline, then by stable document ID.
  Stream<List<AcademicTask>> watchTasks({bool includeDeleted = false});

  Future<void> add(AcademicTask task);

  Future<void> update(AcademicTask task);

  Future<void> delete(String taskId);

  Future<void> complete(String taskId);
}
