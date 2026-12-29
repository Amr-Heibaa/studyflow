import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/local_database.dart';
import '../../../core/utils/account_data.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/sqlite_task_draft_repository.dart';
import '../data/task_draft_failure.dart';
import '../data/task_draft_repository.dart';
import '../domain/task_draft.dart';
import 'task_providers.dart';

/// Turns off automatic retries.
Duration? _noRetry(int retryCount, Object error) => null;

/// The signed-in student's draft repository.
final taskDraftRepositoryProvider = Provider<TaskDraftRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) throw const TaskDraftFailure(TaskDraftError.signedOut);
  return SqliteTaskDraftRepository(ref.watch(localDatabaseProvider), uid: uid);
});

/// Loads one student's drafts.
final taskDraftsOf = FutureProvider.autoDispose
    .family<List<TaskDraft>, TaskDraftRepository>(
      (ref, repository) => repository.list(),
      retry: _noRetry,
    );

/// The signed-in student's drafts.
final taskDraftsProvider = Provider.autoDispose<AsyncValue<List<TaskDraft>>>(
  (ref) =>
      watchAccountData(ref, taskDraftRepositoryProvider, taskDraftsOf.call),
);

/// Gives the draft screens their controller.
final taskDraftControllerProvider =
    NotifierProvider.autoDispose<TaskDraftController, AsyncValue<void>>(
      TaskDraftController.new,
      retry: _noRetry,
    );

/// Adds, edits and deletes drafts.
class TaskDraftController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() {
    ref.watch(currentUidProvider);
    return const AsyncData(null);
  }

  /// Adds a new draft.
  Future<TaskDraftFailure?> add({
    required String id,
    required String title,
    required String notes,
  }) {
    final now = ref.read(taskClockProvider).now();
    final draft = TaskDraft(
      id: id,
      title: title,
      notes: notes,
      createdAt: now,
      updatedAt: now,
    );
    return _run((drafts) => drafts.add(draft));
  }

  /// Saves changes to a draft.
  Future<TaskDraftFailure?> edit(
    TaskDraft existing, {
    required String title,
    required String notes,
  }) {
    final draft = TaskDraft(
      id: existing.id,
      title: title,
      notes: notes,
      createdAt: existing.createdAt,
      updatedAt: ref.read(taskClockProvider).now(),
    );
    return _run((drafts) => drafts.update(draft));
  }

  /// Deletes a draft.
  Future<TaskDraftFailure?> delete(String draftId) =>
      _run((drafts) => drafts.delete(draftId));

  /// Runs one change, then reloads the list.
  Future<TaskDraftFailure?> _run(
    Future<void> Function(TaskDraftRepository drafts) action,
  ) async {
    final ref = this.ref;
    if (ref.read(currentUidProvider) == null) {
      return const TaskDraftFailure(TaskDraftError.signedOut);
    }
    if (state.isLoading) return const TaskDraftFailure(TaskDraftError.storage);
    state = const AsyncLoading();
    try {
      final drafts = ref.read(taskDraftRepositoryProvider);
      await action(drafts);
      if (ref.mounted) {
        ref.invalidate(taskDraftsOf(drafts));
        state = const AsyncData(null);
      }
      return null;
    } catch (error, stackTrace) {
      final failure = error is TaskDraftFailure
          ? error
          : const TaskDraftFailure(TaskDraftError.storage);
      if (ref.mounted) state = AsyncError(failure, stackTrace);
      return failure;
    }
  }
}
