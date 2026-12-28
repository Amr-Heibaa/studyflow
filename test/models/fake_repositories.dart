import 'dart:async';

import 'package:studyflow/features/courses/data/course_repository.dart';
import 'package:studyflow/features/profile/data/student_repository.dart';
import 'package:studyflow/features/tasks/data/task_repository.dart';
import 'package:studyflow/models/models.dart';

final class FakeStudentRepository implements StudentRepository {
  FakeStudentRepository({StudentProfile? seed}) : _profile = seed;

  StudentProfile? _profile;
  final _changes = StreamController<StudentProfile?>.broadcast();

  StudentProfile? get value => _profile;

  @override
  Stream<StudentProfile?> watchProfile() => Stream.multi((controller) {
    final subscription = _changes.stream.listen(
      controller.add,
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
    controller.add(_profile);
  });

  @override
  Future<void> updateProfile(StudentProfile profile) async {
    final current = _profile;
    if (current == null) {
      throw StateError('Student profile does not exist.');
    }
    if (profile.uid != current.uid) {
      throw StateError('Student profile UID cannot change.');
    }
    _profile = profile;
    _changes.add(profile);
  }

  Future<void> close() => _changes.close();
}

final class FakeCourseRepository implements CourseRepository {
  FakeCourseRepository({required this.now, Iterable<Course> seed = const []})
    : _courses = [...seed];

  final DateTime Function() now;
  final List<Course> _courses;
  final _changes = StreamController<List<Course>>.broadcast();

  List<Course> get values => List.unmodifiable(_courses);

  @override
  Stream<List<Course>> watchCourses({bool includeArchived = false}) =>
      Stream.multi((controller) {
        List<Course> visible(List<Course> courses) {
          final result =
              courses
                  .where((course) => includeArchived || !course.isArchived)
                  .toList()
                ..sort((left, right) {
                  final byName = left.name.compareTo(right.name);
                  return byName != 0 ? byName : left.id.compareTo(right.id);
                });
          return List.unmodifiable(result);
        }

        final subscription = _changes.stream.listen(
          (courses) => controller.add(visible(courses)),
          onError: controller.addError,
          onDone: controller.close,
        );
        controller.onCancel = subscription.cancel;
        controller.add(visible(_courses));
      });

  @override
  Future<void> add(Course course) async {
    if (_courses.any((existing) => existing.id == course.id)) {
      throw StateError('Course ${course.id} already exists.');
    }
    _courses.add(course);
    _emit();
  }

  @override
  Future<void> update(Course course) async {
    final index = _courses.indexWhere((existing) => existing.id == course.id);
    if (index < 0) throw StateError('Course ${course.id} does not exist.');
    _courses[index] = course;
    _emit();
  }

  @override
  Future<void> archive(String courseId) async {
    final index = _indexOf(courseId);
    final timestamp = now();
    _courses[index] = _courses[index].copyWith(
      isArchived: true,
      archivedAt: timestamp,
      updatedAt: timestamp,
    );
    _emit();
  }

  @override
  Future<void> restore(String courseId) async {
    final index = _indexOf(courseId);
    _courses[index] = _courses[index].copyWith(
      isArchived: false,
      archivedAt: null,
      updatedAt: now(),
    );
    _emit();
  }

  int _indexOf(String courseId) {
    final index = _courses.indexWhere((course) => course.id == courseId);
    if (index < 0) throw StateError('Course $courseId does not exist.');
    return index;
  }

  void _emit() => _changes.add(List.unmodifiable(_courses));

  Future<void> close() => _changes.close();
}

final class FakeTaskRepository implements TaskRepository {
  FakeTaskRepository({
    required this.now,
    Iterable<AcademicTask> seed = const [],
  }) : _tasks = [...seed];

  final DateTime Function() now;
  final List<AcademicTask> _tasks;
  final _changes = StreamController<List<AcademicTask>>.broadcast();

  List<AcademicTask> get values => List.unmodifiable(_tasks);

  @override
  Stream<List<AcademicTask>> watchTasks({bool includeDeleted = false}) =>
      Stream.multi((controller) {
        List<AcademicTask> visible(List<AcademicTask> tasks) {
          final result =
              tasks.where((task) => includeDeleted || !task.isDeleted).toList()
                ..sort((left, right) {
                  final byDeadline = left.deadline.compareTo(right.deadline);
                  return byDeadline != 0
                      ? byDeadline
                      : left.id.compareTo(right.id);
                });
          return List.unmodifiable(result);
        }

        final subscription = _changes.stream.listen(
          (tasks) => controller.add(visible(tasks)),
          onError: controller.addError,
          onDone: controller.close,
        );
        controller.onCancel = subscription.cancel;
        controller.add(visible(_tasks));
      });

  @override
  Future<void> add(AcademicTask task) async {
    if (_tasks.any((existing) => existing.id == task.id)) {
      throw StateError('Task ${task.id} already exists.');
    }
    _tasks.add(task);
    _emit();
  }

  @override
  Future<void> update(AcademicTask task) async {
    final index = _tasks.indexWhere((existing) => existing.id == task.id);
    if (index < 0) throw StateError('Task ${task.id} does not exist.');
    final current = _tasks[index];
    if (current.status != AcademicTaskStatus.completed &&
        task.status == AcademicTaskStatus.completed) {
      throw StateError('Use complete() to finish an active task.');
    }
    _tasks[index] = task.copyWith(
      remainingMinutes: current.status == AcademicTaskStatus.completed
          ? 0
          : task.remainingMinutes,
      status: current.status == AcademicTaskStatus.completed
          ? AcademicTaskStatus.completed
          : task.status,
      completedAt: current.completedAt,
    );
    _emit();
  }

  @override
  Future<void> delete(String taskId) async {
    final index = _indexOf(taskId);
    final timestamp = now();
    _tasks[index] = _tasks[index].copyWith(
      deletedAt: timestamp,
      updatedAt: timestamp,
    );
    _emit();
  }

  @override
  Future<void> complete(String taskId) async {
    final index = _indexOf(taskId);
    final task = _tasks[index];
    if (task.isDeleted) {
      throw StateError('Deleted task $taskId cannot be completed.');
    }
    if (task.status == AcademicTaskStatus.completed) return;
    final timestamp = now();
    _tasks[index] = task.copyWith(
      status: AcademicTaskStatus.completed,
      completedAt: timestamp,
      remainingMinutes: 0,
      updatedAt: timestamp,
    );
    _emit();
  }

  int _indexOf(String taskId) {
    final index = _tasks.indexWhere((task) => task.id == taskId);
    if (index < 0) throw StateError('Task $taskId does not exist.');
    return index;
  }

  void _emit() => _changes.add(List.unmodifiable(_tasks));

  Future<void> close() => _changes.close();
}
