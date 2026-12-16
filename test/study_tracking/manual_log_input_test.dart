import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/study_tracking/domain/manual_log_input.dart';
import 'package:studyflow/models/models.dart';

ManualLogInput _input({
  String? courseId = 'course-1',
  String? taskId = 'task-1',
  String minutes = '45',
  int daysAgo = 0,
  String notes = '',
}) => ManualLogInput(
  courseId: courseId,
  taskId: taskId,
  minutesText: minutes,
  daysAgo: daysAgo,
  notes: notes,
);

void main() {
  final now = DateTime.utc(2026, 12, 16, 18);

  group('ManualLogInput.validate', () {
    test('accepts a complete input', () {
      expect(_input().validate(), isEmpty);
    });

    test('requires a course, a task and a duration', () {
      final errors = _input(
        courseId: null,
        taskId: ' ',
        minutes: '',
      ).validate();

      expect(errors.keys, containsAll(['courseId', 'taskId', 'minutes']));
      expect(errors['minutes'], 'Enter how long you studied.');
    });

    test('duration must be whole minutes greater than zero', () {
      for (final bad in ['0', '-5', '12.5', 'abc', '601']) {
        expect(
          _input(minutes: bad).validate(),
          contains('minutes'),
          reason: '"$bad" must be rejected',
        );
      }
      for (final good in ['1', ' 90 ', '600']) {
        expect(_input(minutes: good).validate(), isEmpty, reason: good);
      }
    });

    test('date must be within the last week', () {
      expect(_input(daysAgo: 6).validate(), isEmpty);
      expect(_input(daysAgo: 7).validate(), contains('daysAgo'));
      expect(_input(daysAgo: -1).validate(), contains('daysAgo'));
    });
  });

  group('ManualLogInput.toStudyLog', () {
    test('builds a manual log dated back by whole days', () {
      final log = _input(
        minutes: '90',
        daysAgo: 2,
        notes: '  Chapter 4  ',
      ).toStudyLog(id: 'log-1', now: now);

      expect(log.id, 'log-1');
      expect(log.taskId, 'task-1');
      expect(log.courseId, 'course-1');
      expect(log.sessionId, isNull);
      expect(log.actualMinutes, 90);
      expect(log.method, StudyLogMethod.manual);
      expect(log.notes, 'Chapter 4');
      expect(log.studiedAt, now.subtract(const Duration(days: 2)));
      expect(log.createdAt, now);
    });

    test('blank notes are stored as null', () {
      final log = _input(notes: '   ').toStudyLog(id: 'log-1', now: now);

      expect(log.notes, isNull);
    });

    test('refuses to build from invalid input', () {
      expect(
        () => _input(minutes: '0').toStudyLog(id: 'log-1', now: now),
        throwsStateError,
      );
    });
  });
}
