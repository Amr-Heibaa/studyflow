// SFP-28: real Firestore transactions, local Auth + Firestore emulators only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studyflow/core/services/firebase_bootstrap.dart';
import 'package:studyflow/core/services/firestore_date_codec.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/planner/data/firebase_planner_repository.dart';
import 'package:studyflow/features/planner/data/planner_firestore_codec.dart';
import 'package:studyflow/features/planner/data/planner_profile_time.dart';
import 'package:studyflow/features/planner/data/planner_repository_failure.dart';
import 'package:studyflow/features/planner/domain/plan_result.dart';
import 'package:studyflow/features/planner/domain/planner_repository.dart';
import 'package:studyflow/features/planner/domain/time_slot.dart';
import 'package:studyflow/features/profile/data/firebase_student_repository.dart';
import 'package:studyflow/models/models.dart';

import 'support/emulator_fixture_batch.dart';

class _MutableClock implements Clock {
  _MutableClock(this.value);
  DateTime value;
  @override
  DateTime now() => value;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late FirebaseFirestore db;
  late FirebaseAuthRepository auth;
  var sequence = 0;
  final run = DateTime.now().microsecondsSinceEpoch;
  final now = DateTime.utc(2026, 12, 14, 8); // 10:00 Cairo
  final created = now.subtract(const Duration(days: 3));
  setUpAll(() async {
    TimeZoneBootstrap.initialize();
    final environment = await FirebaseBootstrap.initialize();
    expect(environment.usesEmulator, isTrue, reason: 'Never run against cloud');
    db = FirebaseFirestore.instance;
    auth = FirebaseAuthRepository(auth: FirebaseAuth.instance, firestore: db);
  });
  tearDown(() => auth.logout());

  Future<
    ({
      DocumentReference<Map<String, dynamic>> user,
      FirebasePlannerRepository repo,
      _MutableClock clock,
    })
  >
  seed() async {
    final account = await auth.register(
      fullName: 'Planner fixture',
      email: 'sfp28-$run-${sequence++}@example.test',
      password: 'Password1',
    );
    final user = db.collection('users').doc(account.uid);
    final course = Course(
      id: 'course',
      name: 'Fixture course',
      difficulty: CourseDifficulty.medium,
      color: '#635BDB',
      isArchived: false,
      createdAt: created,
      updatedAt: created,
    );
    final task = AcademicTask(
      id: 'task',
      courseId: course.id,
      title: 'Fixture task',
      type: AcademicTaskType.assignment,
      deadline: now.add(const Duration(days: 3)),
      priority: AcademicTaskPriority.high,
      estimatedMinutes: 130,
      remainingMinutes: 130,
      status: AcademicTaskStatus.pending,
      source: AcademicTaskSource.manual,
      createdAt: created,
      updatedAt: created,
    );
    Map<String, Object?> session(
      String id,
      DateTime start,
      SessionStatus status, {
      bool pin = false,
    }) => encodeNewSession(
      StudySession(
        id: id,
        taskId: task.id,
        courseId: course.id,
        startAt: start,
        endAt: start.add(const Duration(minutes: 30)),
        plannedMinutes: 30,
        status: status,
        isPinned: pin,
        planRevision: 1,
      ),
      created,
    );
    final batch = EmulatorFixtureBatch()
      ..set(
        user.collection('courses').doc(course.id),
        course.toMap(dateCodec: firestoreDateCodec),
      )
      ..set(
        user.collection('tasks').doc(task.id),
        task.toMap(dateCodec: firestoreDateCodec),
      )
      ..set(
        user.collection('availability').doc('weekly'),
        StudyAvailability(
          days: {
            for (var d = 1; d <= 7; d++) d: [MinuteRange(540, 1080)],
          },
          updatedAt: created,
        ).toMap(dateCodec: firestoreDateCodec),
      )
      ..set(
        user.collection('studySessions').doc('kept-pin'),
        session(
          'kept-pin',
          now.add(const Duration(hours: 4)),
          SessionStatus.planned,
          pin: true,
        ),
      )
      ..set(
        user.collection('studySessions').doc('old-future'),
        session(
          'old-future',
          now.add(const Duration(hours: 5)),
          SessionStatus.planned,
        ),
      )
      ..set(
        user.collection('studySessions').doc('old-planned'),
        session(
          'old-planned',
          now.subtract(const Duration(days: 1)),
          SessionStatus.planned,
        ),
      )
      ..set(
        user.collection('studySessions').doc('completed'),
        session(
          'completed',
          now.subtract(const Duration(days: 2)),
          SessionStatus.completed,
        ),
      )
      ..set(
        user.collection('studySessions').doc('missed'),
        session(
          'missed',
          now.subtract(const Duration(days: 2, hours: 2)),
          SessionStatus.missed,
        ),
      )
      ..set(
        user.collection('studySessions').doc('cancelled'),
        session(
          'cancelled',
          now.subtract(const Duration(days: 2, hours: 4)),
          SessionStatus.cancelled,
        ),
      )
      ..update(user.collection('plannerState').doc('current'), {
        'inputRevision': 1,
        'planRevision': 1,
        'generatedFromInputRevision': 0,
        'horizonStart': Timestamp.fromDate(
          now.subtract(const Duration(hours: 10)),
        ),
        'horizonEnd': Timestamp.fromDate(
          now.add(const Duration(days: 6, hours: 14)),
        ),
        'lastAcceptedAt': Timestamp.fromDate(created),
      });
    await batch.commit();
    final clock = _MutableClock(now);
    return (
      user: user,
      repo: FirebasePlannerRepository(
        firestore: db,
        uid: account.uid,
        clock: clock,
      ),
      clock: clock,
    );
  }

  Future<Map<String, Object?>> persisted(
    DocumentReference<Map<String, dynamic>> user,
  ) async {
    const server = GetOptions(source: Source.server);
    final sessions = await user.collection('studySessions').get(server);
    return {
      'state':
          (await user.collection('plannerState').doc('current').get(server))
              .data(),
      'task': (await user.collection('tasks').doc('task').get(server)).data(),
      'sessions': {for (final d in sessions.docs) d.id: d.data()},
    };
  }

  Map<String, dynamic> sessions(Map<String, Object?> data) =>
      Map<String, dynamic>.from(data['sessions']! as Map);
  Map<String, dynamic> state(Map<String, Object?> data) =>
      Map<String, dynamic>.from(data['state']! as Map);

  test('TC-12 generation/rejection writes nothing, accept atomically preserves history and workload', () async {
    final fixture = await seed();
    final before = await persisted(fixture.user);
    final proposal = await fixture.repo.generateProposal();
    expect(proposal.basedOnInputRevision, 1);
    expect(proposal.basedOnPlanRevision, 1);
    expect(await persisted(fixture.user), before); // discard proposal: no write
    await fixture.repo.acceptPlan(proposal);
    final after = await persisted(fixture.user);
    expect(state(after)['planRevision'], 2);
    expect(state(after)['inputRevision'], 1);
    expect(state(after)['generatedFromInputRevision'], 1);
    expect(after['task'], before['task']);
    for (final id in ['old-planned', 'completed', 'missed', 'cancelled']) {
      expect(sessions(after)[id], sessions(before)[id]);
    }
    expect(sessions(after).containsKey('old-future'), isFalse);
    expect(
      sessions(after)['kept-pin']['createdAt'],
      sessions(before)['kept-pin']['createdAt'],
    );
    expect(sessions(after)['kept-pin']['isPinned'], isTrue);
    final planned = (await fixture.repo
        .watchSessions(from: now, to: now.add(const Duration(days: 7)))
        .firstWhere((s) => s.isNotEmpty));
    expect(planned.fold<int>(0, (total, s) => total + s.plannedMinutes), 130);
    expect(
      planned.every((s) => s.planRevision == 2 && s.startAt.isUtc),
      isTrue,
    );
  });

  test(
    'TC-16 input and plan revision staleness leave previous plan unchanged',
    () async {
      final fixture = await seed();
      final proposal = await fixture.repo.generateProposal();
      await fixture.user.collection('plannerState').doc('current').update({
        'inputRevision': FieldValue.increment(1),
      });
      final changed = await persisted(fixture.user);
      await expectLater(
        fixture.repo.acceptPlan(proposal),
        throwsA(isA<StaleProposalException>()),
      );
      expect(await persisted(fixture.user), changed);
      final fresh = await fixture.repo.generateProposal();
      await fixture.repo.acceptPlan(fresh);
      final accepted = await persisted(fixture.user);
      await expectLater(
        fixture.repo.acceptPlan(fresh),
        throwsA(isA<StaleProposalException>()),
      );
      expect(await persisted(fixture.user), accepted);
    },
  );

  test(
    'elapsed time and forged overlapping proposal reject with no writes',
    () async {
      final fixture = await seed();
      final proposal = await fixture.repo.generateProposal();
      final before = await persisted(fixture.user);
      final firstStart = proposal.result.sessions
          .map(
            (session) => resolveProfileSlot(session.slot, 'Africa/Cairo').start,
          )
          .reduce((a, b) => a.isBefore(b) ? a : b);
      fixture.clock.value = firstStart.add(const Duration(seconds: 1));
      await expectLater(
        fixture.repo.acceptPlan(proposal),
        throwsA(isA<StaleProposalException>()),
      );
      expect(await persisted(fixture.user), before);
      fixture.clock.value = now;
      final slot = TimeSlot(
        DateTime.utc(2026, 12, 14, 11),
        DateTime.utc(2026, 12, 14, 11, 30),
      );
      final forged = PlanProposal(
        result: PlanResult(
          sessions: [
            ProposedSession(taskId: 'task', courseId: 'course', slot: slot),
            ProposedSession(
              taskId: 'task',
              courseId: 'course',
              slot: TimeSlot(
                slot.start.add(const Duration(minutes: 10)),
                slot.end.add(const Duration(minutes: 10)),
              ),
            ),
          ],
        ),
        basedOnInputRevision: 1,
        basedOnPlanRevision: 1,
        generatedAt: now,
      );
      await expectLater(
        fixture.repo.acceptPlan(forged),
        throwsA(isA<StaleProposalException>()),
      );
      expect(await persisted(fixture.user), before);
    },
  );

  test(
    'profile time-zone update invalidates a pending proposal atomically',
    () async {
      final fixture = await seed();
      final proposal = await fixture.repo.generateProposal();
      final profileRepo = FirebaseStudentRepository(
        firestore: db,
        uid: fixture.user.id,
        clock: fixture.clock,
      );
      final profile = (await profileRepo.watchProfile().firstWhere(
        (value) => value != null,
      ))!;
      expect(profile.timeZone, 'Africa/Cairo');
      await profileRepo.updateProfile(
        profile.copyWith(fullName: 'Renamed fixture'),
      );
      expect(state(await persisted(fixture.user))['inputRevision'], 1);
      await profileRepo.updateProfile(
        profile.copyWith(timeZone: 'Europe/London'),
      );
      final changed = await persisted(fixture.user);
      expect(state(changed)['inputRevision'], 2);
      expect(state(changed)['planRevision'], 1);
      await expectLater(
        fixture.repo.acceptPlan(proposal),
        throwsA(isA<StaleProposalException>()),
      );
      expect(await persisted(fixture.user), changed);
    },
  );

  test(
    'SFP-49 unpinned move atomically pins and survives a new accepted plan',
    () async {
      final fixture = await seed();
      final before = await persisted(fixture.user);
      final old = sessions(before)['old-future'];
      expect(old['isPinned'], isFalse);
      final destination = TimeSlot(
        DateTime.utc(2026, 12, 14, 16),
        DateTime.utc(2026, 12, 14, 16, 30),
      );
      await expectLater(
        fixture.repo.moveSession(
          sessionId: 'old-future',
          newSlot: TimeSlot(
            DateTime.utc(2026, 12, 14, 20),
            DateTime.utc(2026, 12, 14, 20, 30),
          ),
        ),
        throwsA(isA<InvalidMoveException>()),
      );
      expect(await persisted(fixture.user), before);
      final stale = await fixture.repo.generateProposal();
      await fixture.repo.moveSession(
        sessionId: 'old-future',
        newSlot: destination,
      );
      final after = await persisted(fixture.user);
      final moved = sessions(after)['old-future'];
      expect(moved['isPinned'], isTrue);
      expect(
        moved['startAt'],
        Timestamp.fromDate(DateTime.utc(2026, 12, 14, 14)),
      );
      expect(
        moved['endAt'],
        Timestamp.fromDate(DateTime.utc(2026, 12, 14, 14, 30)),
      );
      expect(moved['plannedMinutes'], old['plannedMinutes']);
      expect(moved['createdAt'], old['createdAt']);
      expect(moved['planRevision'], old['planRevision']);
      expect(state(after)['inputRevision'], state(before)['inputRevision'] + 1);
      expect(state(after)['planRevision'], state(before)['planRevision']);
      expect(
        state(after)['generatedFromInputRevision'],
        state(before)['generatedFromInputRevision'],
      );
      expect(after['task'], before['task']);
      await expectLater(
        fixture.repo.acceptPlan(stale),
        throwsA(isA<StaleProposalException>()),
      );
      expect(await persisted(fixture.user), after);
      final proposal = await fixture.repo.generateProposal();
      expect(
        proposal.result.sessions.where(
          (s) =>
              s.isPinned &&
              s.slot.start == destination.start &&
              s.slot.end == destination.end,
        ),
        hasLength(1),
      );
      await fixture.repo.acceptPlan(proposal);
      final accepted = await persisted(fixture.user);
      final kept = sessions(accepted)['old-future'];
      expect(kept['isPinned'], isTrue);
      expect(kept['startAt'], moved['startAt']);
      expect(kept['endAt'], moved['endAt']);
      expect(kept['createdAt'], old['createdAt']);
      expect(kept['plannedMinutes'], old['plannedMinutes']);
      expect(state(accepted)['inputRevision'], state(after)['inputRevision']);
      expect(state(accepted)['planRevision'], state(after)['planRevision'] + 1);
      expect(accepted['task'], before['task']);
    },
  );

  test(
    'SFP-50 unpin changes only pin and revision; repeated calls are no-ops',
    () async {
      final fixture = await seed();
      final stale = await fixture.repo.generateProposal();
      final before = await persisted(fixture.user);
      await fixture.repo.unpinSession(sessionId: 'kept-pin');
      final after = await persisted(fixture.user);
      expect(after, {
        ...before,
        'state': {...state(before), 'inputRevision': 2},
        'sessions': {
          ...sessions(before),
          'kept-pin': {
            ...sessions(before)['kept-pin'] as Map,
            'isPinned': false,
          },
        },
      });
      await fixture.repo.unpinSession(sessionId: 'kept-pin');
      await fixture.repo.unpinSession(sessionId: 'old-future');
      await expectLater(
        fixture.repo.acceptPlan(stale),
        throwsA(isA<StaleProposalException>()),
      );
      expect(await persisted(fixture.user), after);
    },
  );

  test(
    'SFP-50 concurrent duplicate unpins increment the revision once',
    () async {
      final fixture = await seed();
      final before = await persisted(fixture.user);
      await Future.wait([
        fixture.repo.unpinSession(sessionId: 'kept-pin'),
        fixture.repo.unpinSession(sessionId: 'kept-pin'),
      ]);
      final after = await persisted(fixture.user);
      expect(after, {
        ...before,
        'state': {...state(before), 'inputRevision': 2},
        'sessions': {
          ...sessions(before),
          'kept-pin': {
            ...sessions(before)['kept-pin'] as Map,
            'isPinned': false,
          },
        },
      });
    },
  );

  test(
    'SFP-50 rejects missing and ineligible sessions without writes',
    () async {
      final fixture = await seed();
      final before = await persisted(fixture.user);
      for (final id in [
        'missing',
        'old-planned',
        'completed',
        'cancelled',
        'missed',
      ]) {
        await expectLater(
          fixture.repo.unpinSession(sessionId: id),
          throwsA(
            isA<InvalidUnpinException>().having(
              (error) => error.reason,
              'reason',
              id == 'missing'
                  ? 'This session no longer exists.'
                  : 'Only future planned sessions can be unpinned.',
            ),
          ),
        );
        expect(await persisted(fixture.user), before);
      }
      for (final offset in [0, 1, 31]) {
        fixture.clock.value = now.add(Duration(hours: 4, minutes: offset));
        await expectLater(
          fixture.repo.unpinSession(sessionId: 'kept-pin'),
          throwsA(
            isA<InvalidUnpinException>().having(
              (error) => error.reason,
              'reason',
              'Only future planned sessions can be unpinned.',
            ),
          ),
        );
        expect(await persisted(fixture.user), before);
      }
    },
  );

  test(
    'SFP-50 missing planner state aborts the transaction without changing pin',
    () async {
      final fixture = await seed();
      await deleteFixture(
        fixture.user.collection('plannerState').doc('current'),
      );
      final before = await persisted(fixture.user);
      await expectLater(
        fixture.repo.unpinSession(sessionId: 'kept-pin'),
        throwsA(isA<PlannerRepositoryFailure>()),
      );
      expect(await persisted(fixture.user), before);
    },
  );

  test('SFP-50 moved pin survives acceptance, then can be unpinned, moved and replanned', () async {
    final fixture = await seed();
    final destination = TimeSlot(
      DateTime.utc(2026, 12, 14, 16),
      DateTime.utc(2026, 12, 14, 16, 30),
    );
    await fixture.repo.moveSession(
      sessionId: 'old-future',
      newSlot: destination,
    );
    await fixture.repo.acceptPlan(await fixture.repo.generateProposal());
    final pinned = await persisted(fixture.user);
    expect(sessions(pinned)['old-future']['isPinned'], isTrue);
    expect(
      sessions(pinned)['old-future']['startAt'],
      Timestamp.fromDate(DateTime.utc(2026, 12, 14, 14)),
    );
    await fixture.repo.unpinSession(sessionId: 'old-future');
    final unpinned = await persisted(fixture.user);
    expect(sessions(unpinned)['old-future'], {
      ...sessions(pinned)['old-future'] as Map,
      'isPinned': false,
    });
    final proposal = await fixture.repo.generateProposal();
    expect(
      proposal.result.sessions.any((s) => s.slot.start == destination.start),
      isFalse,
    );
    expect(await persisted(fixture.user), unpinned);
    await fixture.repo.moveSession(
      sessionId: 'old-future',
      newSlot: destination,
    );
    final repinned = await persisted(fixture.user);
    expect(sessions(repinned)['old-future']['isPinned'], isTrue);
    expect(
      state(repinned)['inputRevision'],
      state(unpinned)['inputRevision'] + 1,
    );
    await expectLater(
      fixture.repo.acceptPlan(proposal),
      throwsA(isA<StaleProposalException>()),
    );
    await fixture.repo.unpinSession(sessionId: 'old-future');
    await fixture.repo.acceptPlan(await fixture.repo.generateProposal());
    final accepted = await persisted(fixture.user);
    expect(sessions(accepted).containsKey('old-future'), isFalse);
    expect(accepted['task'], pinned['task']);
  });

  test(
    'SFP-50 owner-scoped repository cannot unpin another account session',
    () async {
      final a = await seed();
      final email = FirebaseAuth.instance.currentUser!.email!;
      final beforeA = await persisted(a.user);
      await auth.logout();
      final b = await seed();
      final beforeB = await persisted(b.user);
      await expectLater(
        a.repo.unpinSession(sessionId: 'kept-pin'),
        throwsA(isA<PlannerRepositoryFailure>()),
      );
      expect(await persisted(b.user), beforeB);
      await auth.logout();
      await auth.login(email: email, password: 'Password1');
      expect(await persisted(a.user), beforeA);
    },
  );

  test('move success preserves identity, pin, duration; rejected move changes nothing', () async {
    final fixture = await seed();
    final before = await persisted(fixture.user);
    final stale = await fixture.repo.generateProposal();
    await fixture.repo.moveSession(
      sessionId: 'kept-pin',
      newSlot: TimeSlot(
        DateTime.utc(2026, 12, 14, 16),
        DateTime.utc(2026, 12, 14, 16, 30),
      ),
    );
    final moved = await persisted(fixture.user);
    final old = sessions(before)['kept-pin'] as Map;
    final fresh = sessions(moved)['kept-pin'] as Map;
    expect(
      fresh['startAt'],
      Timestamp.fromDate(DateTime.utc(2026, 12, 14, 14)),
    );
    expect(fresh['isPinned'], isTrue);
    expect(fresh['plannedMinutes'], old['plannedMinutes']);
    expect(fresh['createdAt'], old['createdAt']);
    expect(state(moved)['inputRevision'], 2);
    expect(state(moved)['planRevision'], 1);
    expect(
      state(moved)['generatedFromInputRevision'],
      state(before)['generatedFromInputRevision'],
    );
    expect(moved['task'], before['task']);
    // Same-time conflict with old-future, and outside availability.
    for (final hour in [15, 20]) {
      await expectLater(
        fixture.repo.moveSession(
          sessionId: 'kept-pin',
          newSlot: TimeSlot(
            DateTime.utc(2026, 12, 14, hour),
            DateTime.utc(2026, 12, 14, hour, 30),
          ),
        ),
        throwsA(isA<InvalidMoveException>()),
      );
      expect(await persisted(fixture.user), moved);
    }
    await expectLater(
      fixture.repo.acceptPlan(stale),
      throwsA(isA<StaleProposalException>()),
    );
    expect(await persisted(fixture.user), moved);
  });

  test(
    'replan around ongoing session preserves its entire document and workload',
    () async {
      final fixture = await seed();
      final ongoing = StudySession(
        id: 'ongoing',
        taskId: 'task',
        courseId: 'course',
        startAt: now.subtract(const Duration(minutes: 15)),
        endAt: now.add(const Duration(minutes: 15)),
        plannedMinutes: 30,
        status: SessionStatus.planned,
        isPinned: false,
        planRevision: 1,
      );
      await setFixture(
        fixture.user.collection('studySessions').doc(ongoing.id),
        encodeNewSession(ongoing, created),
      );
      await fixture.user.collection('plannerState').doc('current').update({
        'inputRevision': FieldValue.increment(1),
      });
      final before = await persisted(fixture.user);
      final proposal = await fixture.repo.generateProposal();
      expect(await persisted(fixture.user), before);
      expect(
        proposal.result.sessions.every(
          (s) => !resolveProfileSlot(
            s.slot,
            'Africa/Cairo',
          ).start.isBefore(ongoing.endAt.add(const Duration(minutes: 10))),
        ),
        isTrue,
      );
      await fixture.repo.acceptPlan(proposal);
      final after = await persisted(fixture.user);
      expect(sessions(after)[ongoing.id], sessions(before)[ongoing.id]);
      expect(after['task'], before['task']);
      expect(state(after)['inputRevision'], 2);
      expect(state(after)['generatedFromInputRevision'], 2);
      expect(state(after)['planRevision'], 2);
      final planned = await fixture.repo
          .watchSessions(from: now, to: now.add(const Duration(days: 7)))
          .firstWhere(
            (s) => s.isNotEmpty && s.every((e) => e.planRevision == 2),
          );
      expect(planned.fold<int>(0, (total, s) => total + s.plannedMinutes), 100);
    },
  );

  test('concurrent acceptance of one revision commits at most once', () async {
    final fixture = await seed();
    final proposal = await fixture.repo.generateProposal();
    Future<bool> accept() async {
      try {
        await fixture.repo.acceptPlan(proposal);
        return true;
      } on StaleProposalException {
        return false;
      } on PlannerRepositoryFailure catch (error) {
        // A contended transaction can exhaust Firestore's retry budget. A
        // sync failure is acceptable only if persisted state below proves
        // exactly one successful revision and the old proposal is stale.
        if (error.message !=
            'The planner could not sync. Check your connection and try again.') {
          rethrow;
        }
        return false;
      }
    }

    final outcomes = await Future.wait([accept(), accept()]);
    expect(outcomes.where((result) => result), hasLength(1));
    final after = await persisted(fixture.user);
    expect(state(after)['planRevision'], 2);
    expect(state(after)['inputRevision'], 1);
    await expectLater(
      fixture.repo.acceptPlan(proposal),
      throwsA(isA<StaleProposalException>()),
    );
    expect(await persisted(fixture.user), after);
  });

  test(
    'MF-01 split availability generates and persists a valid plan',
    () async {
      final fixture = await seed();
      // 09:55 Cairo, so the first session can start at 10:00 (D-048).
      fixture.clock.value = now.subtract(const Duration(minutes: 5));
      final batch = db.batch()
        ..set(
          fixture.user.collection('availability').doc('weekly'),
          StudyAvailability(
            days: {
              DateTime.monday: [MinuteRange(600, 630), MinuteRange(635, 665)],
            },
            updatedAt: created,
          ).toMap(dateCodec: firestoreDateCodec),
        )
        ..update(fixture.user.collection('settings').doc('main'), {
          'sessionMinutes': 30,
          'breakMinutes': 10,
        })
        ..update(fixture.user.collection('plannerState').doc('current'), {
          'inputRevision': 2,
        });
      await batch.commit();
      final before = await persisted(fixture.user);
      final proposal = await fixture.repo.generateProposal();
      expect(await persisted(fixture.user), before);
      expect(proposal.result.sessions.map((s) => [s.slot.start, s.slot.end]), [
        [DateTime.utc(2026, 12, 14, 10), DateTime.utc(2026, 12, 14, 10, 30)],
        [DateTime.utc(2026, 12, 14, 10, 40), DateTime.utc(2026, 12, 14, 11, 5)],
      ]);
      await fixture.repo.acceptPlan(proposal);
      final after = await persisted(fixture.user);
      expect(after['task'], before['task']);
      expect(state(after)['inputRevision'], 2);
      expect(state(after)['planRevision'], 2);
      expect(state(after)['generatedFromInputRevision'], 2);
      final future =
          sessions(after).values
              .cast<Map>()
              .where((s) => s['planRevision'] == 2)
              .toList()
            ..sort(
              (a, b) => (a['startAt'] as Timestamp).compareTo(
                b['startAt'] as Timestamp,
              ),
            );
      expect(future.map((s) => [s['startAt'], s['endAt']]), [
        [
          Timestamp.fromDate(DateTime.utc(2026, 12, 14, 8)),
          Timestamp.fromDate(DateTime.utc(2026, 12, 14, 8, 30)),
        ],
        [
          Timestamp.fromDate(DateTime.utc(2026, 12, 14, 8, 40)),
          Timestamp.fromDate(DateTime.utc(2026, 12, 14, 9, 5)),
        ],
      ]);
    },
  );

  test('conflicting concurrent moves commit exactly one move and revision', () async {
    final fixture = await seed();
    final before = await persisted(fixture.user);
    final slot = TimeSlot(
      DateTime.utc(2026, 12, 14, 16),
      DateTime.utc(2026, 12, 14, 16, 30),
    );
    Future<bool> move(String id) async {
      try {
        await fixture.repo.moveSession(sessionId: id, newSlot: slot);
        return true;
      } on InvalidMoveException {
        return false;
      } on PlannerRepositoryFailure catch (error) {
        // As for concurrent acceptance, tolerate exhausted contention only
        // if the persisted assertions prove exactly one atomic move.
        if (error.message !=
            'The planner could not sync. Check your connection and try again.') {
          rethrow;
        }
        return false;
      }
    }

    final ids = ['kept-pin', 'old-future'];
    final outcomes = await Future.wait(ids.map(move));
    expect(outcomes.where((result) => result), hasLength(1));
    final after = await persisted(fixture.user);
    expect(state(after)['inputRevision'], 2);
    expect(state(after)['planRevision'], 1);
    expect(after['task'], before['task']);
    for (var i = 0; i < ids.length; i++) {
      final id = ids[i];
      if (outcomes[i]) {
        final moved = sessions(after)[id] as Map;
        final original = sessions(before)[id] as Map;
        expect(
          moved['startAt'],
          Timestamp.fromDate(DateTime.utc(2026, 12, 14, 14)),
        );
        expect(moved['isPinned'], isTrue);
        expect(moved['plannedMinutes'], original['plannedMinutes']);
      } else {
        expect(sessions(after)[id], sessions(before)[id]);
      }
    }
  });
}
