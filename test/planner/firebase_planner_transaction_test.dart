// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/planner/data/firebase_planner_repository.dart';
import 'package:studyflow/features/planner/data/planner_repository_failure.dart';
import 'package:studyflow/features/planner/domain/planner_repository.dart';

import '../core/services/fake_firestore.dart';

void main() {
  final now = DateTime.utc(2026, 12, 14, 8);

  FirebasePlannerRepository repository(_TransactionFirestore db) =>
      FirebasePlannerRepository(
        firestore: db,
        uid: 'a',
        clock: FixedClock(now),
      );

  test('unpin retains the refusal reason when the plugin wraps it', () async {
    final db = _TransactionFirestore([null]);
    await expectLater(
      repository(db).unpinSession(sessionId: 'missing'),
      throwsA(
        isA<InvalidUnpinException>().having(
          (e) => e.reason,
          'reason',
          'This session no longer exists.',
        ),
      ),
    );
    expect(db.reads, ['users/a/studySessions/missing']);
  });

  test('unpin maps a Firestore error without a callback refusal', () async {
    final db = _TransactionFirestore([]);
    await expectLater(
      repository(db).unpinSession(sessionId: 's'),
      throwsA(
        isA<PlannerRepositoryFailure>().having(
          (e) => e.message,
          'message',
          'You do not have access to this plan.',
        ),
      ),
    );
    expect(db.reads, isEmpty);
  });

  test('a new transaction attempt does not reuse an earlier refusal', () async {
    final db = _TransactionFirestore([
      null,
      {
        'taskId': 't',
        'courseId': 'c',
        'startAt': Timestamp.fromDate(now.add(const Duration(hours: 1))),
        'endAt': Timestamp.fromDate(now.add(const Duration(minutes: 90))),
        'plannedMinutes': 30,
        'status': 'planned',
        'isPinned': false,
        'planRevision': 1,
      },
    ]);
    await expectLater(
      repository(db).unpinSession(sessionId: 's'),
      throwsA(
        isA<PlannerRepositoryFailure>().having(
          (e) => e.message,
          'message',
          'You do not have access to this plan.',
        ),
      ),
    );
    expect(db.reads, ['users/a/studySessions/s', 'users/a/studySessions/s']);
  });
  test(
    'SFP-39 contested unpin rereads revision and returns a real no-op',
    () async {
      final db = _FencedFirestore([
        _FencedAttempt(now, revision: 1, pinned: true, denyCommit: true),
        _FencedAttempt(now, revision: 2, pinned: false),
      ]);
      await FirebasePlannerRepository(
        firestore: db,
        uid: 'a',
        clock: FixedClock(now),
      ).unpinSession(sessionId: 's');
      expect(db.calls, 2);
      expect(db.writes, [2, 0]);
    },
  );

  test(
    'SFP-39 genuine commit denial with unchanged revision stays denied',
    () async {
      final db = _FencedFirestore([
        _FencedAttempt(now, revision: 1, pinned: true, denyCommit: true),
        _FencedAttempt(now, revision: 1, pinned: true),
      ]);
      await expectLater(
        FirebasePlannerRepository(
          firestore: db,
          uid: 'a',
          clock: FixedClock(now),
        ).unpinSession(sessionId: 's'),
        throwsA(
          isA<PlannerRepositoryFailure>().having(
            (e) => e.message,
            'message',
            'You do not have access to this plan.',
          ),
        ),
      );
      expect(db.calls, 2);
      expect(db.writes, [2, 0]);
    },
  );

  test(
    'SFP-39 denial after revision changes is retried at most once',
    () async {
      final db = _FencedFirestore([
        _FencedAttempt(now, revision: 1, pinned: true, denyCommit: true),
        _FencedAttempt(now, revision: 2, pinned: true, denyCommit: true),
      ]);
      await expectLater(
        FirebasePlannerRepository(
          firestore: db,
          uid: 'a',
          clock: FixedClock(now),
        ).unpinSession(sessionId: 's'),
        throwsA(
          isA<PlannerRepositoryFailure>().having(
            (e) => e.message,
            'message',
            'You do not have access to this plan.',
          ),
        ),
      );
      expect(db.calls, 2);
      expect(db.writes, [2, 2]);
    },
  );

  test('SFP-39 account access loss during contention stays denied', () async {
    final db = _FencedFirestore([
      _FencedAttempt(now, revision: 1, pinned: true, denyCommit: true),
      _FencedAttempt(now, revision: 2, pinned: false, denyReads: true),
    ]);
    await expectLater(
      FirebasePlannerRepository(
        firestore: db,
        uid: 'a',
        clock: FixedClock(now),
      ).unpinSession(sessionId: 's'),
      throwsA(
        isA<PlannerRepositoryFailure>().having(
          (e) => e.message,
          'message',
          'You do not have access to this plan.',
        ),
      ),
    );
    expect(db.calls, 2);
    expect(db.writes, [2, 0]);
  });
}

/// Simulates the Android wrapper losing the Dart exception. This is not an
/// emulator or a persistence fake; unexpected reads/writes fail the test.
class _TransactionFirestore extends FakeFirestore {
  _TransactionFirestore(this.attempts);

  final List<Json?> attempts;
  final reads = <String>[];

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    for (var i = 0; i < attempts.length; i++) {
      try {
        await transactionHandler(_ReadTransaction(attempts[i], reads));
      } catch (_) {
        if (i == attempts.length - 1) {
          throw FirebaseException(plugin: 'cloud_firestore', code: 'unknown');
        }
      }
    }
    throw FirebaseException(
      plugin: 'cloud_firestore',
      code: 'permission-denied',
    );
  }
}

class _ReadTransaction implements Transaction {
  _ReadTransaction(this.session, this.reads);

  final Json? session;
  final List<String> reads;

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> documentReference,
  ) async {
    reads.add(documentReference.path);
    return _SessionSnapshot(session) as DocumentSnapshot<T>;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SessionSnapshot implements DocumentSnapshot<Json> {
  _SessionSnapshot(this.session);

  final Json? session;

  @override
  String get id => 's';

  @override
  Json? data() => session;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Models the commit being refused by the revision rules before the native
/// plugin retries. Every attempted write is counted, not persisted.
class _FencedFirestore extends FakeFirestore {
  _FencedFirestore(this.attempts);
  final List<_FencedAttempt> attempts;
  int calls = 0;
  final writes = <int>[];

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    final attempt = attempts[calls++];
    try {
      final result = await transactionHandler(attempt);
      if (attempt.denyCommit) {
        throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
        );
      }
      return result;
    } finally {
      writes.add(attempt.writes);
    }
  }
}

class _FencedAttempt implements Transaction {
  _FencedAttempt(
    this.now, {
    required this.revision,
    required this.pinned,
    this.denyCommit = false,
    this.denyReads = false,
  });
  final DateTime now;
  final int revision;
  final bool pinned;
  final bool denyCommit;
  final bool denyReads;
  int writes = 0;

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> ref,
  ) async {
    if (denyReads) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    }
    final data = switch (ref.path) {
      'users/a/plannerState/current' => <String, dynamic>{
        'planRevision': 1,
        'inputRevision': revision,
        'generatedFromInputRevision': 1,
      },
      'users/a/studySessions/s' => <String, dynamic>{
        'taskId': 't',
        'courseId': 'c',
        'startAt': Timestamp.fromDate(now.add(const Duration(hours: 1))),
        'endAt': Timestamp.fromDate(now.add(const Duration(minutes: 90))),
        'plannedMinutes': 30,
        'status': 'planned',
        'isPinned': pinned,
        'planRevision': 1,
      },
      _ => throw StateError('Unexpected read: ${ref.path}'),
    };
    return _SessionSnapshot(data) as DocumentSnapshot<T>;
  }

  @override
  Transaction update(
    DocumentReference documentReference,
    Map<Object, Object?> data,
  ) {
    if (![
      'users/a/plannerState/current',
      'users/a/studySessions/s',
    ].contains(documentReference.path)) {
      throw StateError('Unexpected write: ${documentReference.path}');
    }
    writes++;
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
