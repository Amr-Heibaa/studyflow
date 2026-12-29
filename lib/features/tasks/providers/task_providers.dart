import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../../../core/utils/account_data.dart';
import '../../../core/utils/clock.dart';
import '../../../models/academic_enums.dart';
import '../../../models/academic_task.dart';
import '../../../models/course.dart';
import '../../auth/providers/auth_providers.dart';
import '../../courses/providers/course_providers.dart';
import '../data/firebase_task_repository.dart';
import '../data/task_repository.dart';
import '../data/task_repository_failure.dart';
import '../domain/task_form_input.dart';

typedef TaskIdGenerator = String Function();
typedef TaskRepositoryFactory = TaskRepository Function(String uid);

// Disables automatic provider retries.
Duration? _noRetry(int retryCount, Object error) => null;

final taskClockProvider = Provider<Clock>((ref) => const SystemClock());

final taskIdGeneratorProvider = Provider<TaskIdGenerator>((ref) {
  final random = Random.secure();
  const alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  return () => List.generate(
    20,
    (_) => alphabet[random.nextInt(alphabet.length)],
  ).join();
});

final taskRepositoryFactoryProvider = Provider<TaskRepositoryFactory>((ref) {
  final firestore = ref.watch(firestoreProvider);
  final clock = ref.watch(taskClockProvider);
  return (uid) => FirebaseTaskRepository(firestore, clock, uid: uid);
});

final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) {
    throw const TaskRepositoryFailure(TaskRepositoryError.signedOut);
  }
  return ref.watch(taskRepositoryFactoryProvider)(uid);
});

/// One account's tasks (SFP-48). Invalidate it to retry a read.
final tasksOf = StreamProvider.autoDispose
    .family<List<AcademicTask>, TaskRepository>(
      (ref, repository) => repository.watchTasks(),
      retry: _noRetry,
    );

final tasksProvider = Provider.autoDispose<AsyncValue<List<AcademicTask>>>(
  (ref) => watchAccountData(ref, taskRepositoryProvider, tasksOf.call),
);

/// Includes archived courses so old active tasks keep their course name.
final taskCoursesProvider = Provider.autoDispose<AsyncValue<List<Course>>>(
  (ref) => watchAccountData(ref, courseRepositoryProvider, allCoursesOf.call),
);

final taskByIdProvider = Provider.autoDispose.family<AcademicTask?, String>((
  ref,
  taskId,
) {
  final tasks = ref.watch(tasksProvider).value;
  if (tasks == null) return null;
  for (final task in tasks) {
    if (task.id == taskId) return task;
  }
  return null;
});

final taskFilterProvider = NotifierProvider<TaskFilterController, TaskFilter>(
  TaskFilterController.new,
);

class TaskFilterController extends Notifier<TaskFilter> {
  @override
  TaskFilter build() {
    ref.watch(currentUidProvider);
    return const TaskFilter();
  }

  // Updates the task search text.
  void setSearch(String value) => state = state.copyWith(search: value);
  // Updates the course filter.
  void setCourse(String? value) => state = state.copyWith(courseId: value);
  // Updates the task type filter.
  void setType(AcademicTaskType? value) => state = state.copyWith(type: value);
  // Updates the task status filter.
  void setStatus(AcademicTaskStatus? value) =>
      state = state.copyWith(status: value);
  // Updates the priority filter.
  void setPriority(AcademicTaskPriority? value) =>
      state = state.copyWith(priority: value);
  // Resets the task filters.
  void clear() => state = const TaskFilter();
}

final filteredTasksProvider =
    Provider.autoDispose<AsyncValue<List<AcademicTask>>>((ref) {
      final filters = ref.watch(taskFilterProvider);
      return ref
          .watch(tasksProvider)
          .whenData((tasks) => List.unmodifiable(tasks.where(filters.matches)));
    });

final class TaskFilter {
  const TaskFilter({
    this.search = '',
    this.courseId,
    this.type,
    this.status,
    this.priority,
  });

  final String search;
  final String? courseId;
  final AcademicTaskType? type;
  final AcademicTaskStatus? status;
  final AcademicTaskPriority? priority;

  int get activeFilterCount =>
      [courseId, type, status, priority].where((value) => value != null).length;

  // Checks whether a task matches all selected filters.
  bool matches(AcademicTask task) {
    final query = search.trim().toLowerCase();
    return (query.isEmpty || task.title.toLowerCase().contains(query)) &&
        (courseId == null || task.courseId == courseId) &&
        (type == null || task.type == type) &&
        (status == null || task.status == status) &&
        (priority == null || task.priority == priority);
  }

  // Creates an updated set of filters.
  TaskFilter copyWith({
    String? search,
    Object? courseId = _unset,
    Object? type = _unset,
    Object? status = _unset,
    Object? priority = _unset,
  }) => TaskFilter(
    search: search ?? this.search,
    courseId: identical(courseId, _unset) ? this.courseId : courseId as String?,
    type: identical(type, _unset) ? this.type : type as AcademicTaskType?,
    status: identical(status, _unset)
        ? this.status
        : status as AcademicTaskStatus?,
    priority: identical(priority, _unset)
        ? this.priority
        : priority as AcademicTaskPriority?,
  );
}

const _unset = Object();

final taskControllerProvider =
    NotifierProvider.autoDispose<TaskController, AsyncValue<void>>(
      TaskController.new,
      retry: _noRetry,
    );

class TaskController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() {
    ref.watch(currentUidProvider);
    return const AsyncData(null);
  }

  // Creates a task through the repository.
  Future<TaskActionResult> add(TaskFormInput input, {required String taskId}) {
    final task = input.createTask(
      id: taskId,
      now: ref.read(taskClockProvider).now(),
    );
    return _run(() => ref.read(taskRepositoryProvider).add(task));
  }

  // Saves the edited task through the repository.
  Future<TaskActionResult> update(AcademicTask existing, TaskFormInput input) {
    final task = input.updateTask(
      existing,
      now: ref.read(taskClockProvider).now(),
    );
    return _run(() => ref.read(taskRepositoryProvider).update(task));
  }

  // Requests a soft delete.
  Future<TaskActionResult> delete(String taskId) =>
      _run(() => ref.read(taskRepositoryProvider).delete(taskId));

  // Requests task completion.
  Future<TaskActionResult> complete(String taskId) =>
      _run(() => ref.read(taskRepositoryProvider).complete(taskId));

  // Runs an action and reports its loading or result state.
  Future<TaskActionResult> _run(Future<void> Function() action) async {
    if (state.isLoading) {
      return const TaskActionResult.failure(
        TaskRepositoryFailure(TaskRepositoryError.unknown),
      );
    }
    state = const AsyncLoading();
    final ref = this.ref; // Unmounted once the account changes.
    try {
      await action();
      if (ref.mounted) state = const AsyncData(null);
      return const TaskActionResult.success();
    } on TaskRepositoryFailure catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return TaskActionResult.failure(error);
    } on Object catch (_, stackTrace) {
      const failure = TaskRepositoryFailure(TaskRepositoryError.unknown);
      if (ref.mounted) state = AsyncError(failure, stackTrace);
      return const TaskActionResult.failure(failure);
    }
  }
}

final class TaskActionResult {
  const TaskActionResult.success() : failure = null;
  const TaskActionResult.failure(this.failure);

  final TaskRepositoryFailure? failure;
  bool get isSuccess => failure == null;
}
