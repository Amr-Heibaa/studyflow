import '../domain/task_draft.dart';

/// The draft actions the app needs.
abstract interface class TaskDraftRepository {
  /// Gets all drafts.
  Future<List<TaskDraft>> list();

  /// Adds a draft.
  Future<void> add(TaskDraft draft);

  /// Updates a draft.
  Future<void> update(TaskDraft draft);

  /// Deletes a draft.
  Future<void> delete(String draftId);
}
