import '../domain/task_draft.dart';

/// Task drafts of one student on this phone (SFP-62, D-058).
///
/// An implementation belongs to one account. It never reads, changes or
/// deletes a draft of another one: such a draft is reported as not found.
/// Failures are `TaskDraftFailure`s.
abstract interface class TaskDraftRepository {
  /// The last edited draft first.
  Future<List<TaskDraft>> list();

  Future<void> add(TaskDraft draft);

  /// Stores title, notes and `updatedAt`; `createdAt` never changes.
  Future<void> update(TaskDraft draft);

  /// Permanent: a draft has no history to keep.
  Future<void> delete(String draftId);
}
