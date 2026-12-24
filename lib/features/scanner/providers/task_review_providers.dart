import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/academic_enums.dart';
import '../../../models/academic_task.dart';
import '../../auth/providers/auth_providers.dart';
import '../../tasks/data/task_repository.dart';
import '../../tasks/data/task_repository_failure.dart';
import '../../tasks/domain/task_form_input.dart';
import '../../tasks/providers/task_providers.dart';

/// Saves the one task of an open S20, auto-disposed with the screen.
final taskReviewControllerProvider =
    NotifierProvider.autoDispose<TaskReviewController, AsyncValue<void>>(
      TaskReviewController.new,
    );

/// Writes a confirmed scan to the shared `TaskRepository` exactly once.
///
/// One scan has one task ID, reused by every retry, and the repository never
/// overwrites an existing ID. When a write fails without a clear answer the
/// task may be stored already, so "already exists" on the retry means that the
/// earlier write landed. Fields the student edited since then are applied to
/// that same task; everything else keeps its stored value, because the task may
/// have been changed, studied or completed elsewhere (D-036, D-039).
class TaskReviewController extends Notifier<AsyncValue<void>> {
  late String? _owner;
  late String _taskId;
  bool _saved = false;

  /// Versions whose write failed without saying whether it landed.
  final _unconfirmed = <AcademicTask>[];

  /// Whether an earlier attempt may have stored the task.
  bool get mayBeSaved => _unconfirmed.isNotEmpty;

  /// Whether a save that ended with [failure] may still have been stored.
  static bool isUnconfirmed(TaskRepositoryFailure failure) =>
      failure.code == TaskRepositoryError.unavailable ||
      failure.code == TaskRepositoryError.unknown;

  @override
  AsyncValue<void> build() {
    // User-scoped (SF-009): another account starts with another task.
    _owner = ref.watch(currentUidProvider);
    // Keeps the local copy of the tasks current for [_stored], whose first
    // answer may come from Firestore's cache.
    ref.listen(tasksProvider, (_, _) {});
    _taskId = ref.watch(taskIdGeneratorProvider)();
    _saved = false;
    _unconfirmed.clear();
    return const AsyncData(null);
  }

  /// Saves [input], which must be valid. Returns whether the task is stored.
  Future<bool> save(TaskFormInput input) async {
    final owner = _owner; // Reading the state may already rebuild this.
    // The answer, or the tap, may come after the account has changed.
    bool isStale() => !ref.mounted || ref.read(currentUidProvider) != owner;
    if (isStale() || state.isLoading || _saved) return false;
    final task = input
        .createTask(id: _taskId, now: ref.read(taskClockProvider).now())
        .copyWith(source: AcademicTaskSource.ocr);
    state = const AsyncLoading();
    try {
      await _write(task);
      if (isStale()) return false;
      _saved = true;
      state = const AsyncData(null);
      return true;
    } on Object catch (error, stackTrace) {
      if (isStale()) return false;
      final failure = error is TaskRepositoryFailure
          ? error
          : const TaskRepositoryFailure(TaskRepositoryError.unknown);
      if (isUnconfirmed(failure)) _unconfirmed.add(task);
      state = AsyncError(failure, stackTrace);
      return false;
    }
  }

  Future<void> _write(AcademicTask task) async {
    final repository = ref.read(taskRepositoryProvider);
    final earlier = List.of(_unconfirmed);
    try {
      await repository.add(task);
    } on TaskRepositoryFailure catch (failure) {
      if (failure.code != TaskRepositoryError.alreadyExists ||
          earlier.isEmpty) {
        rethrow;
      }
      if (earlier.every((version) => _hasSameContent(version, task))) return;
      final stored = await _stored(repository, task.id);
      final edited = _withEdits(stored, earlier, task);
      if (edited != stored) await repository.update(edited);
    }
  }

  static bool _hasSameContent(AcademicTask a, AcademicTask b) =>
      a.copyWith(createdAt: b.createdAt, updatedAt: b.updatedAt) == b;

  /// The stored task, once the local copy has it.
  static Future<AcademicTask> _stored(TaskRepository repository, String id) =>
      repository
          .watchTasks(includeDeleted: true)
          .expand((tasks) => tasks.where((task) => task.id == id))
          .first
          .timeout(const Duration(seconds: 10));

  /// [stored] with the fields of [task] that differ from an [earlier] version.
  static AcademicTask _withEdits(
    AcademicTask stored,
    List<AcademicTask> earlier,
    AcademicTask task,
  ) {
    T pick<T>(T Function(AcademicTask) field) =>
        earlier.any((version) => field(version) != field(task))
        ? field(task)
        : field(stored);
    return stored.copyWith(
      courseId: pick((task) => task.courseId),
      title: pick((task) => task.title),
      description: pick((task) => task.description),
      type: pick((task) => task.type),
      deadline: pick((task) => task.deadline),
      priority: pick((task) => task.priority),
      // The repository derives the remaining minutes from the estimate.
      estimatedMinutes: pick((task) => task.estimatedMinutes),
    );
  }
}
