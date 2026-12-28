// ignore_for_file: subtype_of_sealed_class
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/services/firestore_date_codec.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/study_tracking/data/firebase_study_log_repository.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository_failure.dart';
import 'package:studyflow/models/models.dart';

import '../core/services/fake_firestore.dart';

final now = DateTime.utc(2026, 12, 20, 12);
final log = StudyLog(
  id: 'l',
  taskId: 't',
  courseId: 'c',
  studiedAt: now,
  actualMinutes: 15,
  method: StudyLogMethod.manual,
  createdAt: now,
);
final denied = isA<StudyLogRepositoryFailure>().having(
  (e) => e.code,
  'code',
  StudyLogRepositoryError.permissionDenied,
);

void main() {
  FirebaseStudyLogRepository repo(_Db db) =>
      FirebaseStudyLogRepository(db, FixedClock(now), uid: 'a');

  test(
    'SFP-39 contested distinct log recalculates the latest workload',
    () async {
      final db = _Db([_Attempt(1, 60, denyCommit: true), _Attempt(2, 40)]);
      expect(
        await repo(db).recordStudySession(log),
        StudyLogWriteResult.recorded,
      );
      expect(db.calls, 2);
      expect(db.attempts.map((a) => a.remainingWrite), [45, 25]);
      expect(db.attempts.map((a) => a.writes), [3, 3]);
    },
  );
  test('SFP-39 contested duplicate returns an idempotent no-op', () async {
    final db = _Db([
      _Attempt(1, 60, denyCommit: true),
      _Attempt(2, 45, exists: true),
    ]);
    expect(
      await repo(db).recordStudySession(log),
      StudyLogWriteResult.alreadyRecorded,
    );
    expect(db.attempts.map((a) => a.writes), [3, 0]);
  });
  test('SFP-39 genuine permission denial stays denied', () async {
    final db = _Db([_Attempt(1, 60, denyCommit: true), _Attempt(1, 60)]);
    await expectLater(repo(db).recordStudySession(log), throwsA(denied));
    expect(db.attempts.map((a) => a.writes), [3, 0]);
    expect(db.calls, 2);
  });
  test('SFP-39 retry does not write after losing account access', () async {
    final db = _Db([
      _Attempt(1, 60, denyCommit: true),
      _Attempt(2, 40, denyRead: true),
    ]);
    await expectLater(repo(db).recordStudySession(log), throwsA(denied));
    expect(db.attempts.map((a) => a.writes), [3, 0]);
    expect(db.calls, 2);
  });
  test('SFP-39 retry is bounded', () async {
    final db = _Db([
      _Attempt(1, 60, denyCommit: true),
      _Attempt(2, 40, denyCommit: true),
    ]);
    await expectLater(repo(db).recordStudySession(log), throwsA(denied));
    expect(db.calls, 2);
  });
}

class _Db extends FakeFirestore {
  _Db(this.attempts);
  final List<_Attempt> attempts;
  int calls = 0;
  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> handler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    final attempt = attempts[calls++];
    final result = await handler(attempt);
    if (attempt.denyCommit) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    }
    return result;
  }
}

class _Attempt implements Transaction {
  _Attempt(
    this.revision,
    this.remaining, {
    this.denyCommit = false,
    this.denyRead = false,
    this.exists = false,
  });
  final int revision, remaining;
  final bool denyCommit, denyRead, exists;
  int writes = 0;
  int? remainingWrite;
  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> ref,
  ) async {
    if (denyRead) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    }
    final data = switch (ref.path) {
      'users/a/studyLogs/l' =>
        exists ? log.toMap(dateCodec: firestoreDateCodec) : null,
      'users/a/plannerState/current' => <String, dynamic>{
        'inputRevision': revision,
      },
      'users/a/tasks/t' => AcademicTask(
        id: 't',
        courseId: 'c',
        title: 'Task',
        type: AcademicTaskType.assignment,
        deadline: now.add(const Duration(days: 1)),
        priority: AcademicTaskPriority.medium,
        estimatedMinutes: 60,
        remainingMinutes: remaining,
        status: AcademicTaskStatus.pending,
        source: AcademicTaskSource.manual,
        createdAt: now,
        updatedAt: now,
      ).toMap(dateCodec: firestoreDateCodec),
      _ => throw StateError('Unexpected read ${ref.path}'),
    };
    return _Snapshot(ref.path.split('/').last, data) as DocumentSnapshot<T>;
  }

  @override
  Transaction update(DocumentReference ref, Map<Object, Object?> data) {
    if (ref.path == 'users/a/tasks/t') {
      remainingWrite = data['remainingMinutes'] as int;
    } else if (ref.path != 'users/a/plannerState/current') {
      throw StateError('Unexpected update ${ref.path}');
    }
    writes++;
    return this;
  }

  @override
  Transaction set<T>(DocumentReference<T> ref, T data, [SetOptions? options]) {
    if (ref.path != 'users/a/studyLogs/l') {
      throw StateError('Unexpected set ${ref.path}');
    }
    writes++;
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Snapshot implements DocumentSnapshot<Json> {
  _Snapshot(this.id, this.value);
  @override
  final String id;
  final Json? value;
  @override
  bool get exists => value != null;
  @override
  Json? data() => value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
