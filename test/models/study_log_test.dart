import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

final _studiedAt = DateTime.utc(2026, 12, 8, 9, 50);
final _createdAt = DateTime.utc(2026, 12, 8, 10);

StudyLog _sessionLog({int actualMinutes = 50, String? notes}) => StudyLog(
  id: StudyLog.idForSession('session-42'),
  taskId: 'task-1',
  courseId: 'course-1',
  sessionId: 'session-42',
  studiedAt: _studiedAt,
  actualMinutes: actualMinutes,
  method: StudyLogMethod.timer,
  notes: notes,
  createdAt: _createdAt,
);

StudyLog _manualLog() => StudyLog(
  id: 'log-standalone-1',
  taskId: 'task-1',
  courseId: 'course-1',
  studiedAt: _studiedAt,
  actualMinutes: 30,
  method: StudyLogMethod.manual,
  createdAt: _createdAt,
);

void main() {
  group('StudyLog', () {
    test('round-trips all fields', () {
      final log = _sessionLog(notes: 'Chapter 3 done');

      final map = log.toMap();
      final decoded = StudyLog.fromMap(id: log.id, map: map);

      expect(map, isNot(contains('id')));
      expect(map.keys, {
        'taskId',
        'courseId',
        'sessionId',
        'studiedAt',
        'actualMinutes',
        'method',
        'notes',
        'createdAt',
      });
      expect(map['method'], 'timer');
      expect(decoded, log);
      expect(decoded.isForSession, isTrue);
    });

    test('serializes absent nullable fields as null', () {
      final map = _manualLog().toMap();

      expect(map, containsPair('sessionId', null));
      expect(map, containsPair('notes', null));
      expect(map['method'], 'manual');
    });

    test('normalizes instants to UTC', () {
      final local = DateTime(2026, 12, 8, 11, 50);
      final log = _manualLog().copyWith(studiedAt: local, createdAt: local);

      expect(log.studiedAt.isUtc, isTrue);
      expect(log.studiedAt, local.toUtc());
    });

    test('session log ID is deterministic', () {
      expect(StudyLog.idForSession('abc'), 'session_abc');
      expect(StudyLog.idForSession('abc'), StudyLog.idForSession('abc'));
      expect(StudyLog.idForSession('abc'), isNot(StudyLog.idForSession('abd')));
    });

    test('rejects a session log whose ID is not derived from the session', () {
      expect(
        () => _sessionLog().copyWith(id: 'random-id'),
        throwsA(isA<ModelValidationException>()),
      );
    });

    test('rejects a standalone log that uses the session prefix', () {
      expect(
        () => _manualLog().copyWith(id: 'session_fake'),
        throwsA(isA<ModelValidationException>()),
      );
    });

    test('rejects empty or slash IDs', () {
      expect(
        () => StudyLog.idForSession(''),
        throwsA(isA<ModelValidationException>()),
      );
      expect(
        () => StudyLog.idForSession('a/b'),
        throwsA(isA<ModelValidationException>()),
      );
      expect(
        () => _manualLog().copyWith(id: ' '),
        throwsA(isA<ModelValidationException>()),
      );
    });

    test('requires actualMinutes greater than zero', () {
      for (final minutes in [0, -5]) {
        expect(
          () => _sessionLog(actualMinutes: minutes),
          throwsA(isA<ModelValidationException>()),
        );
      }
    });

    test('rejects blank notes and a study time after creation', () {
      expect(
        () => _sessionLog(notes: '   '),
        throwsA(isA<ModelValidationException>()),
      );
      expect(
        () => _manualLog().copyWith(
          studiedAt: _createdAt.add(const Duration(minutes: 1)),
        ),
        throwsA(isA<ModelValidationException>()),
      );
    });

    test('reports missing and wrongly typed fields', () {
      final map = _manualLog().toMap()..remove('studiedAt');
      expect(
        () => StudyLog.fromMap(id: 'log-standalone-1', map: map),
        throwsFormatException,
      );

      final badMethod = _manualLog().toMap()..['method'] = 'guess';
      expect(
        () => StudyLog.fromMap(id: 'log-standalone-1', map: badMethod),
        throwsFormatException,
      );
    });
  });
}
