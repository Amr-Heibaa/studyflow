import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/firestore_date_codec.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/time_zone_converter.dart';
import '../../../models/models.dart';
import '../domain/engine/scheduling_engine.dart';
import '../domain/plan_result.dart';
import '../domain/planner_engine.dart';
import '../domain/planner_input.dart';
import '../domain/planner_repository.dart';
import '../domain/session_unpin.dart';
import '../domain/time_slot.dart';
import 'planner_firestore_codec.dart';
import 'planner_profile_time.dart';
import 'planner_repository_failure.dart';
import 'planner_snapshot.dart';

/// Defines proposal generation without persisting it.
abstract interface class PlannerProposalRepository
    implements PlannerRepository {
  // Generates a plan proposal without writing data.
  Future<PlanProposal> generateProposal();
}

/// Plans for one owner without changing persisted workload.
final class FirebasePlannerRepository implements PlannerProposalRepository {
  FirebasePlannerRepository({
    required FirebaseFirestore firestore,
    required String uid,
    this._clock = const SystemClock(),
    this._engine = const SchedulingEngine(),
  }) : _db = firestore,
       _uid = uid {
    if (uid.trim().isEmpty || uid.contains('/')) {
      throw const PlannerRepositoryFailure('Sign in to use the planner.');
    }
  }

  final FirebaseFirestore _db;
  final String _uid;
  final Clock _clock;
  final PlannerEngine _engine;
  static const _server = GetOptions(source: Source.server);

  DocumentReference<Map<String, dynamic>> get _user =>
      _db.collection('users').doc(_uid);
  DocumentReference<Map<String, dynamic>> get _state =>
      _user.collection('plannerState').doc('current');
  CollectionReference<Map<String, dynamic>> get _sessions =>
      _user.collection('studySessions');
  DateTime get _now => _clock.now().toUtc();

  // Streams the owner's accepted study sessions.
  @override
  Stream<List<StudySession>> watchSessions({
    required DateTime from,
    required DateTime to,
  }) {
    if (!from.isBefore(to)) {
      return Stream.value(const <StudySession>[]);
    }
    // SFP-46: transform the source directly so cancellation does not wait
    // for the next Firestore event (including after sign-out).
    return _sessions
        .where(
          'startAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(from.toUtc()),
        )
        .where('startAt', isLessThan: Timestamp.fromDate(to.toUtc()))
        .orderBy('startAt')
        .snapshots(includeMetadataChanges: true)
        .where((snapshot) => !snapshot.metadata.hasPendingWrites)
        .map((snapshot) {
          final sessions =
              snapshot.docs
                  .map((doc) => decodeStudySession(doc.id, doc.data()))
                  .toList()
                ..sort((a, b) {
                  final c = a.startAt.compareTo(b.startAt);
                  return c == 0 ? a.id.compareTo(b.id) : c;
                });
          return List<StudySession>.unmodifiable(sessions);
        })
        .transform(
          _watchErrors<List<StudySession>>(
            'Stored study sessions are invalid.',
          ),
        );
  }

  @override
  Stream<PlannerState> watchPlannerState() => _state
      .snapshots(includeMetadataChanges: true)
      .where(
        (snapshot) =>
            !snapshot.metadata.hasPendingWrites &&
            !(snapshot.metadata.isFromCache && !snapshot.exists),
      )
      .map(_decodeState)
      .transform(
        _watchErrors<PlannerState>('Stored planner state is invalid.'),
      );

  // Preserve the original terminal error behavior and safe typed messages.
  static StreamTransformer<T, T> _watchErrors<T>(String invalidDataMessage) =>
      StreamTransformer.fromHandlers(
        handleError: (error, stackTrace, sink) => sink
          ..addError(switch (error) {
            FirebaseException error => _failure(error),
            FormatException() => PlannerRepositoryFailure(invalidDataMessage),
            _ => error,
          }, stackTrace)
          ..close(),
      );

  // Generates a plan proposal without writing data.
  @override
  Future<PlanProposal> generateProposal() => _guard(() async {
    final PlannerSnapshot snapshot;
    final DateTime now;
    final PlanResult result;
    try {
      snapshot = await _readSnapshot();
      now = _now;
      result = _engine.generatePlan(snapshot.inputAt(now));
      // Validates proposed times before presenting them; no writes here.
      snapshot.validateProposal(result.sessions, now);
    } on StaleProposalException {
      throw const PlannerRepositoryFailure(
        'Planning data or time changed. Refresh and generate a new plan.',
      );
    }
    return PlanProposal(
      result: PlanResult(
        sessions: List.unmodifiable(result.sessions),
        warnings: List.unmodifiable([
          ...result.warnings,
          ...snapshot.unprojectablePinWarnings(now),
        ]),
        explanations: Map.unmodifiable(result.explanations),
      ),
      basedOnInputRevision: snapshot.state.inputRevision,
      basedOnPlanRevision: snapshot.state.planRevision,
      generatedAt: now,
    );
  });

  // Revalidates and saves the accepted plan atomically.
  @override
  Future<void> acceptPlan(PlanProposal proposal) => _guard(
    () async {
      final proposed = List<ProposedSession>.unmodifiable(
        proposal.result.sessions,
      );
      final snapshot = await _readSnapshot();
      _requireProposalRevisions(snapshot.state, proposal);
      await _transaction((transaction) async {
        // Read revisions inside the transaction to detect concurrent input changes.
        final current = _decodeState(await transaction.get(_state));
        _requireProposalRevisions(current, proposal);
        _requireSameRevisions(current, snapshot.state);
        // Recheck session documents so concurrent updates cannot overwrite history.
        await _verifySessions(transaction, snapshot.sessions);
        final now = _now;
        if (proposal.generatedAt.toUtc().isAfter(now) ||
            LocalDate.fromDateTime(snapshot.wall(proposal.generatedAt)) !=
                LocalDate.fromDateTime(snapshot.wall(now))) {
          throw const StaleProposalException(
            'The planning day changed. Regenerate the proposal.',
          );
        }
        final candidates = snapshot.validateProposal(proposed, now);
        final future = snapshot.futureSessions(now);
        final keptIds = {
          for (final s in candidates)
            if (s.id.isNotEmpty) s.id,
        };
        final removed = future.where((s) => !keptIds.contains(s.id)).toList();
        // Reject oversized replacements rather than splitting the transaction.
        if (removed.length + candidates.length + 1 > 500) {
          throw const PlannerRepositoryFailure(
            'The plan is too large to save atomically. Increase the session duration and regenerate.',
          );
        }
        final today = LocalDate.fromDateTime(snapshot.wall(now));
        final horizonStart = profileDayBoundary(today, snapshot.timeZone);
        final horizonEnd = profileDayBoundary(
          today.addDays(PlanInput.horizonDays),
          snapshot.timeZone,
        );
        final stamp = Timestamp.fromDate(now);
        for (final old in removed) {
          transaction.delete(_sessions.doc(old.id));
        }
        for (final session in candidates) {
          if (session.id.isNotEmpty) {
            // Keep the valid pin’s document ID and original creation time.
            transaction.update(_sessions.doc(session.id), {
              'planRevision': current.planRevision + 1,
              'updatedAt': stamp,
            });
          } else {
            transaction.set(_sessions.doc(), encodeNewSession(session, now));
          }
        }
        transaction.update(_state, {
          'planRevision': current.planRevision + 1,
          'generatedFromInputRevision': current.inputRevision,
          'horizonStart': Timestamp.fromDate(horizonStart),
          'horizonEnd': Timestamp.fromDate(horizonEnd),
          'lastAcceptedAt': stamp,
        });
        return current;
      });
    },
    invalidTime: const StaleProposalException(
      'The proposal contains an invalid local time. Regenerate the plan.',
    ),
  );

  // Validates and saves a manual session move.
  @override
  Future<void> moveSession({
    required String sessionId,
    required TimeSlot newSlot,
  }) => _guard(
    () async {
      try {
        if (sessionId.trim().isEmpty || sessionId.contains('/')) {
          throw const InvalidMoveException('Invalid session.');
        }
        final snapshot = await _readSnapshot();
        await _transaction((transaction) async {
          final current = _decodeState(await transaction.get(_state));
          _requireSameRevisions(current, snapshot.state);
          await _verifySessions(transaction, snapshot.sessions);
          final now = _now;
          final moved = snapshot.validateMove(sessionId, newSlot, now);
          transaction.update(_sessions.doc(sessionId), {
            'startAt': Timestamp.fromDate(moved.startAt),
            'endAt': Timestamp.fromDate(moved.endAt),
            'isPinned': moved.isPinned,
            'updatedAt': Timestamp.fromDate(now),
          });
          transaction.update(_state, {
            'inputRevision': current.inputRevision + 1,
          });
          return current;
        });
      } on StaleProposalException {
        throw const InvalidMoveException(
          'The plan changed. Refresh it and try again.',
        );
      }
    },
    invalidTime: const InvalidMoveException(
      'Choose an unambiguous valid local time.',
    ),
  );

  @override
  Future<void> unpinSession({required String sessionId}) => _guard(() async {
    if (sessionId.trim().isEmpty || sessionId.contains('/')) {
      throw const InvalidUnpinException('Invalid session.');
    }
    final target = _sessions.doc(sessionId);
    await _transaction((transaction) async {
      // The owner-scoped document is re-read on every automatic retry.
      final doc = await transaction.get(target);
      final data = doc.data();
      final session = data == null ? null : decodeStudySession(doc.id, data);
      if (!validateUnpin(session, _now)) return null;

      final current = _decodeState(await transaction.get(_state));
      // The revision read may take time. Check the same persisted session
      // against the current clock just before both writes.
      final now = _now;
      validateUnpin(session, now);
      transaction.update(target, {'isPinned': false});
      transaction.update(_state, {'inputRevision': current.inputRevision + 1});
      return current;
    });
  });

  /// Read server snapshots with unchanged revisions; never use pending local data.
  Future<PlannerSnapshot> _readSnapshot() async {
    final before = _decodeState(await _serverDocument(_state));
    final profile = StudentProfile.fromMap(
      uid: _uid,
      map: _requiredData(await _serverDocument(_user)),
      dateCodec: firestoreDateCodec,
    );
    final now = _now;
    final date = LocalDate.fromDateTime(profileWallTime(now, profile.timeZone));
    final weekly = await _serverDocument(
      _user.collection('availability').doc('weekly'),
    );
    final settings = await _serverDocument(
      _user.collection('settings').doc('main'),
    );
    final courses = await _serverQuery(_user.collection('courses'));
    final tasks = await _serverQuery(_user.collection('tasks'));
    final classes = await _serverQuery(_user.collection('classes'));
    // Include an extra local day in case midnight passes.
    final overrides = await _serverQuery(
      _user
          .collection('availabilityOverrides')
          .where('localDate', isGreaterThanOrEqualTo: date.toIsoString())
          .where(
            'localDate',
            isLessThan: date.addDays(PlanInput.horizonDays + 1).toIsoString(),
          ),
    );
    final sessions = await _serverQuery(
      _sessions.where('status', isEqualTo: SessionStatus.planned.name),
    );
    // Allow a UTC margin for local-day and clock changes.
    final logs = await _serverQuery(
      _user
          .collection('studyLogs')
          .where(
            'studiedAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(
              now.subtract(const Duration(days: 2)),
            ),
          )
          .where(
            'studiedAt',
            isLessThan: Timestamp.fromDate(now.add(const Duration(days: 2))),
          ),
    );
    final after = _decodeState(await _serverDocument(_state));
    _requireSameRevisions(before, after);
    return PlannerSnapshot(
      state: before,
      timeZone: profile.timeZone,
      readDay: date,
      courses: [
        for (final d in courses.docs)
          Course.fromMap(
            id: d.id,
            map: d.data(),
            dateCodec: firestoreDateCodec,
          ),
      ],
      tasks: [
        for (final d in tasks.docs)
          AcademicTask.fromMap(
            id: d.id,
            map: d.data(),
            dateCodec: firestoreDateCodec,
          ),
      ],
      classes: [
        for (final d in classes.docs)
          TimetableClass.fromMap(
            id: d.id,
            map: d.data(),
            dateCodec: firestoreDateCodec,
          ),
      ],
      availability: weekly.exists
          ? StudyAvailability.fromMap(
              map: _requiredData(weekly),
              dateCodec: firestoreDateCodec,
            )
          : StudyAvailability.empty(
              updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
            ),
      settings: settings.exists
          ? UserSettings.fromMap(
              map: _requiredData(settings),
              dateCodec: firestoreDateCodec,
            )
          : UserSettings.defaults(
              updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
            ),
      overrides: [
        for (final d in overrides.docs)
          AvailabilityOverride.fromMap(
            id: d.id,
            map: d.data(),
            dateCodec: firestoreDateCodec,
          ),
      ],
      sessions: [
        for (final d in sessions.docs) decodeStudySession(d.id, d.data()),
      ],
      logs: [
        for (final d in logs.docs)
          StudyLog.fromMap(
            id: d.id,
            map: d.data(),
            dateCodec: firestoreDateCodec,
          ),
      ],
    );
  }

  // Reads a document from the server.
  Future<DocumentSnapshot<Map<String, dynamic>>> _serverDocument(
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    final snapshot = await ref.get(_server);
    _requireServer(snapshot.metadata);
    return snapshot;
  }

  // Reads a query from the server.
  Future<QuerySnapshot<Map<String, dynamic>>> _serverQuery(
    Query<Map<String, dynamic>> query,
  ) async {
    final snapshot = await query.get(_server);
    _requireServer(snapshot.metadata);
    for (final doc in snapshot.docs) {
      _requireServer(doc.metadata);
    }
    return snapshot;
  }

  // Rejects cached or pending local snapshots.
  static void _requireServer(SnapshotMetadata metadata) {
    if (metadata.isFromCache || metadata.hasPendingWrites) {
      throw const PlannerRepositoryFailure(
        'Wait for your changes to sync before planning.',
      );
    }
  }

  // Returns the data from a required document.
  static Map<String, dynamic> _requiredData(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) =>
      snapshot.data() ??
      (throw const PlannerRepositoryFailure('Account setup is incomplete.'));

  // Decodes planner state from Firestore.
  static PlannerState _decodeState(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) => decodePlannerState(_requiredData(snapshot));

  // Rejects data when planner revisions differ.
  static void _requireSameRevisions(PlannerState a, PlannerState b) {
    if (!sameRevisions(a, b)) {
      throw const StaleProposalException(
        'Planning data changed. Regenerate the proposal.',
      );
    }
  }

  // Rejects a stale plan proposal.
  static void _requireProposalRevisions(
    PlannerState state,
    PlanProposal proposal,
  ) {
    if (state.inputRevision != proposal.basedOnInputRevision ||
        state.planRevision != proposal.basedOnPlanRevision) {
      throw const StaleProposalException(
        'The proposal is stale. Regenerate the plan.',
      );
    }
  }

  // Checks session documents before writes.
  Future<void> _verifySessions(
    Transaction tx,
    List<StudySession> sessions,
  ) async {
    for (final old in sessions) {
      final doc = await tx.get(_sessions.doc(old.id));
      if (!doc.exists) {
        throw const StaleProposalException(
          'A study session changed. Regenerate the plan.',
        );
      }
      final actual = decodeStudySession(doc.id, _requiredData(doc));
      if (actual.taskId != old.taskId ||
          actual.courseId != old.courseId ||
          actual.status != old.status ||
          actual.isPinned != old.isPinned ||
          actual.startAt != old.startAt ||
          actual.endAt != old.endAt ||
          actual.planRevision != old.planRevision ||
          actual.plannedMinutes != old.plannedMinutes) {
        throw const StaleProposalException(
          'A study session changed. Regenerate the plan.',
        );
      }
    }
  }

  /// Runs [body] in a transaction and reports its own refusal. On Android the
  /// Firestore plugin can replace an error thrown by [body] with an `unknown`
  /// one, depending on timing, which would hide the reason from the student.
  Future<void> _transaction(
    Future<PlannerState?> Function(Transaction) body,
  ) async {
    PlannerState? deniedRevision;
    FirebaseException? deniedError;
    for (var attempt = 0; ; attempt++) {
      (Object, StackTrace)? refusal;
      PlannerState? attemptedRevision;
      try {
        await _db.runTransaction((transaction) async {
          refusal = null;
          attemptedRevision = null;
          try {
            // A concurrent commit can make the exact revision rule reject
            // this commit before Android retries it. Only retry after an
            // authenticated transaction read proves the revision changed.
            // The original body then revalidates everything, with no bypass.
            final denied = deniedRevision;
            if (denied != null) {
              final latest = _decodeState(await transaction.get(_state));
              if (latest.inputRevision == denied.inputRevision &&
                  latest.planRevision == denied.planRevision) {
                throw deniedError!;
              }
            }
            attemptedRevision = await body(transaction);
          } catch (error, stack) {
            refusal = (error, stack);
            rethrow;
          }
        });
        return;
      } on FirebaseException catch (error) {
        if (refusal case (final error, final stack)) {
          Error.throwWithStackTrace(error, stack);
        }
        // Do not retry genuine refusals, no-ops, failed reads, or a second
        // rejected commit. Native Firestore retry behavior remains intact.
        if (attempt != 0 ||
            error.code != 'permission-denied' ||
            attemptedRevision == null) {
          rethrow;
        }
        deniedRevision = attemptedRevision;
        deniedError = error;
      }
    }
  }

  // Runs a planner operation and maps its failures.
  Future<T> _guard<T>(
    Future<T> Function() action, {
    Exception invalidTime = const PlannerRepositoryFailure(
      'A local time is invalid. Review your schedule.',
    ),
  }) async {
    try {
      return await action();
    } on FirebaseException catch (error) {
      throw _failure(error);
    } on InvalidTimeZoneException {
      throw const PlannerRepositoryFailure(
        'Choose a valid time zone in your profile before planning.',
      );
    } on TimeZoneDatabaseNotInitializedException {
      throw const PlannerRepositoryFailure(
        'Time-zone data is unavailable. Restart the app and try again.',
      );
    } on TimeZoneConversionException {
      throw invalidTime;
    } on FormatException {
      throw invalidTime;
    } on ModelValidationException {
      throw const PlannerRepositoryFailure('Stored planning data is invalid.');
    } on ArgumentError {
      throw const PlannerRepositoryFailure('Stored planning data is invalid.');
    } on StateError {
      throw const PlannerRepositoryFailure(
        'The planner could not complete the operation. Refresh and try again.',
      );
    }
  }

  // Maps a Firebase error to a planner failure.
  static PlannerRepositoryFailure _failure(FirebaseException error) =>
      PlannerRepositoryFailure(switch (error.code) {
        'permission-denied' ||
        'unauthenticated' => 'You do not have access to this plan.',
        'unavailable' ||
        'deadline-exceeded' ||
        'aborted' ||
        'network-request-failed' =>
          'The planner could not sync. Check your connection and try again.',
        _ => 'The planner could not complete the operation. Try again.',
      });
}
