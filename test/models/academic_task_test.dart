import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

import 'model_fixtures.dart';

void main() {
  group('AcademicTask', () {
    test('round-trips all required, optional and enum fields', () {
      final completedAt = DateTime.utc(2026, 12, 5, 10);
      final deletedAt = DateTime.utc(2026, 12, 6, 10);
      final task = buildAcademicTask(
        status: AcademicTaskStatus.completed,
        completedAt: completedAt,
        deletedAt: deletedAt,
      );

      final map = task.toMap();
      final decoded = AcademicTask.fromMap(id: task.id, map: map);

      expect(map, isNot(contains('id')));
      expect(map.keys, {
        'courseId',
        'title',
        'description',
        'type',
        'deadline',
        'priority',
        'estimatedMinutes',
        'remainingMinutes',
        'status',
        'source',
        'createdAt',
        'updatedAt',
        'completedAt',
        'deletedAt',
      });
      expect(map['type'], 'project');
      expect(map['priority'], 'high');
      expect(map['status'], 'completed');
      expect(map['source'], 'manual');
      expect(decoded, task);
      expect(decoded.isDeleted, isTrue);
    });

    test('serializes cleared nullable fields as null', () {
      final task = buildAcademicTask().copyWith(
        description: null,
        deletedAt: null,
      );

      expect(task.toMap(), containsPair('description', null));
      expect(task.toMap(), containsPair('completedAt', null));
      expect(task.toMap(), containsPair('deletedAt', null));
      expect(task.isDeleted, isFalse);
    });

    test('rejects invalid duration, workload and completion state', () {
      expect(
        () => AcademicTask(
          id: '',
          courseId: '',
          title: '',
          description: '',
          type: AcademicTaskType.assignment,
          deadline: deadline,
          priority: AcademicTaskPriority.low,
          estimatedMinutes: 0,
          remainingMinutes: -1,
          status: AcademicTaskStatus.completed,
          source: AcademicTaskSource.ocr,
          createdAt: updatedAt,
          updatedAt: createdAt,
        ),
        throwsA(
          isA<ModelValidationException>().having(
            (error) => error.errors,
            'errors',
            containsAll([
              'id is required',
              'courseId is required',
              'title is required',
              'description must be null or non-empty',
              'estimatedMinutes must be greater than zero',
              'remainingMinutes cannot be negative',
              'completedAt must be set only when the task is completed',
              'updatedAt cannot be before createdAt',
            ]),
          ),
        ),
      );
    });

    test('rejects invalid storage types and enum values', () {
      final invalidMinutes = buildAcademicTask().toMap()
        ..['estimatedMinutes'] = 30.5;
      final invalidSource = buildAcademicTask().toMap()..['source'] = 'scan';

      expect(
        () => AcademicTask.fromMap(id: 'task-1', map: invalidMinutes),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => AcademicTask.fromMap(id: 'task-1', map: invalidSource),
        throwsA(isA<FormatException>()),
      );
    });

    test('round-trips every task enum storage value', () {
      for (final type in AcademicTaskType.values) {
        final task = buildAcademicTask().copyWith(type: type);
        final decoded = AcademicTask.fromMap(id: task.id, map: task.toMap());
        expect(task.toMap()['type'], type.name);
        expect(decoded.type, type);
      }

      for (final priority in AcademicTaskPriority.values) {
        final task = buildAcademicTask().copyWith(priority: priority);
        final decoded = AcademicTask.fromMap(id: task.id, map: task.toMap());
        expect(task.toMap()['priority'], priority.name);
        expect(decoded.priority, priority);
      }

      for (final source in AcademicTaskSource.values) {
        final task = buildAcademicTask().copyWith(source: source);
        final decoded = AcademicTask.fromMap(id: task.id, map: task.toMap());
        expect(task.toMap()['source'], source.name);
        expect(decoded.source, source);
      }

      for (final status in AcademicTaskStatus.values) {
        final completedAt = status == AcademicTaskStatus.completed
            ? DateTime.utc(2026, 12, 6, 12)
            : null;
        final task = buildAcademicTask().copyWith(
          status: status,
          completedAt: completedAt,
        );
        final decoded = AcademicTask.fromMap(id: task.id, map: task.toMap());
        expect(task.toMap()['status'], status.name);
        expect(decoded.status, status);
      }
    });

    test('accepts the duration and remaining-work boundaries', () {
      final task = buildAcademicTask().copyWith(
        estimatedMinutes: 1,
        remainingMinutes: 0,
      );

      expect(task.estimatedMinutes, 1);
      expect(task.remainingMinutes, 0);
    });

    test('rejects missing or wrongly typed required storage fields', () {
      final missingTitle = buildAcademicTask().toMap()..remove('title');
      final wrongDeadline = buildAcademicTask().toMap()
        ..['deadline'] = 'tomorrow';

      expect(
        () => AcademicTask.fromMap(id: 'task-1', map: missingTitle),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => AcademicTask.fromMap(id: 'task-1', map: wrongDeadline),
        throwsA(isA<FormatException>()),
      );
    });

    test('accepts explicit null optional storage fields', () {
      final map = buildAcademicTask().toMap()
        ..['description'] = null
        ..['completedAt'] = null
        ..['deletedAt'] = null;

      final task = AcademicTask.fromMap(id: 'task-1', map: map);

      expect(task.description, isNull);
      expect(task.completedAt, isNull);
      expect(task.deletedAt, isNull);
    });

    test('derives overdue with an exclusive deadline boundary', () {
      final task = buildAcademicTask();

      expect(
        task.isOverdueAt(deadline.subtract(const Duration(microseconds: 1))),
        isFalse,
      );
      expect(task.isOverdueAt(deadline), isFalse);
      expect(
        task.isOverdueAt(deadline.add(const Duration(microseconds: 1))),
        isTrue,
      );

      final completed = task.copyWith(
        status: AcademicTaskStatus.completed,
        completedAt: deadline,
      );
      expect(
        completed.isOverdueAt(deadline.add(const Duration(days: 1))),
        isFalse,
      );
    });
  });
}
