import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/academic_enums.dart';
import '../../../models/academic_task.dart';
import '../../auth/providers/auth_providers.dart';
import '../../tasks/data/task_repository.dart';
import '../../tasks/data/task_repository_failure.dart';
import '../../tasks/domain/task_form_input.dart';
import '../../tasks/providers/task_providers.dart';

/// Gives the review screen its controller.
final taskReviewControllerProvider =
    NotifierProvider.autoDispose<TaskReviewController, AsyncValue<void>>(
      TaskReviewController.new,
    );

/// Saves the scanned task only once.
class TaskReviewController extends Notifier<AsyncValue<void>> {
  late String? _owner;
  late String _taskId;
  bool _saved = false;

  final _unconfirmed = <AcademicTask>[];

  /// True if an earlier try may have saved the task.
  bool get mayBeSaved => _unconfirmed.isNotEmpty;

  /// Checks if a failed save may still have worked.
  static bool isUnconfirmed(TaskRepositoryFailure failure) =>
      failure.code == TaskRepositoryError.unavailable ||
      failure.code == TaskRepositoryError.unknown;

  @override
  AsyncValue<void> build() {
    _owner = ref.watch(currentUidProvider);
    ref.listen(tasksProvider, (_, _) {});
    _taskId = ref.watch(taskIdGeneratorProvider)();
    _saved = false;
    _unconfirmed.clear();
    return const AsyncData(null);
  }

  /// Saves the task and returns true if it worked.
  Future<bool> save(TaskFormInput input) async {
    final owner = _owner;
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

  /// Adds the task, or updates it after a retry.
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

  /// Checks if two tasks have the same details.
  static bool _hasSameContent(AcademicTask a, AcademicTask b) =>
      a.copyWith(createdAt: b.createdAt, updatedAt: b.updatedAt) == b;

  /// Gets the saved task.
  static Future<AcademicTask> _stored(TaskRepository repository, String id) =>
      repository
          .watchTasks(includeDeleted: true)
          .expand((tasks) => tasks.where((task) => task.id == id))
          .first
          .timeout(const Duration(seconds: 10));

  /// Applies the student's new edits to the saved task.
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
      estimatedMinutes: pick((task) => task.estimatedMinutes),
    );
  }
}
