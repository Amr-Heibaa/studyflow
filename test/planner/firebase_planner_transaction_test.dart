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
