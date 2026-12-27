// SF-026 (SFP-30): when a new plan is proposed automatically. No Firebase.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/providers/calendar_providers.dart';
import 'package:studyflow/features/onboarding/domain/setup_defaults.dart';
import 'package:studyflow/features/onboarding/providers/onboarding_providers.dart';
import 'package:studyflow/features/planner/data/firebase_planner_repository.dart';
import 'package:studyflow/features/planner/domain/plan_result.dart';
import 'package:studyflow/features/planner/domain/planner_repository.dart';
import 'package:studyflow/features/planner/providers/planner_providers.dart';
import 'package:studyflow/features/planner/providers/planner_view_provider.dart';
import 'package:studyflow/features/planner/providers/replanning_provider.dart';
import 'package:studyflow/features/settings/providers/settings_providers.dart';
import 'package:studyflow/features/study_tracking/data/study_log_repository.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/model_fixtures.dart';
import '../study_tracking/fake_study_log_repository.dart';

final _now = DateTime.utc(2026, 12, 14, 8);

class _Clock implements Clock {
  DateTime value = _now;
  @override
  DateTime now() => value;
}

class _Account extends Notifier<String?> {
  @override
  String? build() => 'student-a';
  void switchTo(String? uid) => state = uid;
}

final _accountProvider = NotifierProvider<_Account, String?>(_Account.new);

StudySession _session(String id, DateTime start) => StudySession(
  id: id,
  taskId: 't1',
  courseId: 'c1',
  startAt: start,
  endAt: start.add(const Duration(minutes: 30)),
  plannedMinutes: 30,
  status: SessionStatus.planned,
  isPinned: false,
  planRevision: 1,
);

/// Stores revisions and sessions like Firestore does, and streams them.
class _Planner implements PlannerProposalRepository {
  _Planner(this.clock);

  final _Clock clock;
  final _changes = StreamController<void>.broadcast();
  List<StudySession> sessions = [];
  PlannerState state = const PlannerState(
    planRevision: 1,
    inputRevision: 1,
    generatedFromInputRevision: 1,
  );
  Completer<void>? gate;
  Exception? error;
  int generated = 0;
  int accepted = 0;

  /// What every planning-affecting repository write does.
  void bumpInput() {
    state = PlannerState(
      planRevision: state.planRevision,
      inputRevision: state.inputRevision + 1,
      generatedFromInputRevision: state.generatedFromInputRevision,
      lastAcceptedAt: state.lastAcceptedAt,
    );
    _changes.add(null);
  }

  Stream<T> _live<T>(T Function() read) => Stream.multi((controller) {
    final changes = _changes.stream.listen((_) => controller.add(read()));
    controller.onCancel = changes.cancel;
    controller.add(read());
  });

  @override
  Future<PlanProposal> generateProposal() async {
    generated++;
    final inputRevision = state.inputRevision;
    final planRevision = state.planRevision;
    await gate?.future;
    if (error case final error?) throw error;
    return PlanProposal(
      result: const PlanResult(),
      basedOnInputRevision: inputRevision,
      basedOnPlanRevision: planRevision,
      generatedAt: clock.value,
    );
  }

  @override
  Future<void> acceptPlan(PlanProposal proposal) async {
    if (proposal.basedOnInputRevision != state.inputRevision) {
      throw const StaleProposalException('Stale');
    }
    accepted++;
    state = PlannerState(
      planRevision: state.planRevision + 1,
      inputRevision: state.inputRevision,
      generatedFromInputRevision: state.inputRevision,
      lastAcceptedAt: clock.value,
    );
    _changes.add(null);
  }

  @override
  Stream<PlannerState> watchPlannerState() => _live(() => state);

  @override
  Stream<List<StudySession>> watchSessions({
    required DateTime from,
    required DateTime to,
  }) => _live(
    () => [
      for (final s in sessions)
        if (!s.startAt.isBefore(from) && s.startAt.isBefore(to)) s,
    ],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  late _Clock clock;
  late _Planner a;
  late _Planner b;
  setUp(() {
    clock = _Clock();
    a = _Planner(clock);
    b = _Planner(clock);
  });

  Future<ProviderContainer> start({int remainingMinutes = 120}) async {
    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWith((ref) => ref.watch(_accountProvider)),
        plannerRepositoryFactoryProvider.overrideWithValue(
          (uid) => uid == 'student-a' ? a : b,
        ),
        plannerClockProvider.overrideWithValue(clock),
        calendarTimeZoneProvider.overrideWithValue(
          const AsyncData('Africa/Cairo'),
        ),
        tasksProvider.overrideWithValue(
          AsyncData([
            buildAcademicTask(id: 't1')
                .copyWith(courseId: 'c1', remainingMinutes: remainingMinutes),
          ]),
        ),
        taskCoursesProvider.overrideWithValue(
          AsyncData([buildCourse(id: 'c1')]),
        ),
        userSettingsProvider.overrideWithValue(
          AsyncData(UserSettings.defaults(updatedAt: _now)),
        ),
        planningSetupProvider.overrideWithValue(
          const AsyncData(PlanningSetupStatus(hasStudyTime: true)),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(plannerProposalProvider, (_, _) {});
    container.listen(adaptiveReplanProvider, (_, _) {});
    await pumpEventQueue();
    return container;
  }

  PlanProposal? proposal(ProviderContainer c) =>
      c.read(plannerProposalProvider).value;

  test('an up-to-date plan is not replanned', () async {
    a.sessions = [_session('next', _now.add(const Duration(hours: 1)))];
    final container = await start();
    expect(a.generated, 0);
    expect(proposal(container), isNull);
  });

  test('a first plan is only made when the student asks', () async {
    a.state = const PlannerState.initial();
    await start();
    a.bumpInput();
    await pumpEventQueue();
    expect(a.generated, 0);
  });

  test('one planning change makes one proposal and no loop', () async {
    final container = await start();
    a.bumpInput();
    await pumpEventQueue();
    expect(a.generated, 1);
    expect(proposal(container)?.basedOnInputRevision, 2);
    expect(a.accepted, 0);

    // Refreshed streams are not a new change.
    a._changes.add(null);
    container.invalidate(plannerViewProvider);
    await pumpEventQueue();
    expect(a.generated, 1);
  });

  test('a change during generation is proposed again afterwards', () async {
    final container = await start();
    a.gate = Completer<void>();
    a.bumpInput();
    await pumpEventQueue();
    a.bumpInput();
    await pumpEventQueue();
    expect(a.generated, 1);
    a.gate!.complete();
    await pumpEventQueue();
    expect(a.generated, 2);
    expect(proposal(container)?.basedOnInputRevision, 3);
  });

  test('TC-12 a rejected change is not proposed again, a new one is', () async {
    final container = await start();
    a.bumpInput();
    await pumpEventQueue();
    container.read(plannerProposalProvider.notifier).reject();
    await pumpEventQueue();
    expect(a.generated, 1);
    expect(proposal(container), isNull);
    expect(a.accepted, 0);

    a.bumpInput();
    await pumpEventQueue();
    expect(a.generated, 2);
  });

  test('accepting ends the replanning', () async {
    final container = await start();
    a.bumpInput();
    await pumpEventQueue();
    expect(
      await container.read(plannerProposalProvider.notifier).accept(),
      isTrue,
    );
    await pumpEventQueue();
    expect(a.generated, 1);
    expect(container.read(plannerViewProvider).requireValue.needsReplan, false);
  });

  test('a proposal under review is never replaced', () async {
    final container = await start();
    final replan = container.read(adaptiveReplanProvider.notifier);
    a.bumpInput();
    await pumpEventQueue();
    final reviewed = proposal(container);

    replan.startReview();
    a.bumpInput();
    await pumpEventQueue();
    expect(proposal(container), same(reviewed));
    expect(a.generated, 1);

    // The change is proposed once the outdated review is closed.
    replan.endReview();
    await pumpEventQueue();
    expect(a.generated, 2);
    expect(proposal(container)?.basedOnInputRevision, 3);
  });

  test(
    'a change proposed again and rejected in the review stays rejected',
    () async {
      final container = await start();
      final replan = container.read(adaptiveReplanProvider.notifier);
      replan.startReview();
      a.bumpInput();
      await pumpEventQueue();
      await container.read(plannerProposalProvider.notifier).generate();
      replan.endReview();
      await pumpEventQueue();
      expect(a.generated, 1);
      expect(proposal(container), isNull);
    },
  );

  test('a failed generation is not repeated until something changes', () async {
    a.error = Exception('offline');
    await start();
    a.bumpInput();
    await pumpEventQueue();
    expect(a.generated, 1);
  });

  test('TC-07 a missed session is proposed again, the plan is kept', () async {
    final missed = _session('missed', _now.subtract(const Duration(hours: 1)));
    a.sessions = [missed];
    final container = await start();
    expect(a.generated, 1);
    expect(proposal(container), isNotNull);
    expect(a.accepted, 0);
    expect(a.sessions, [same(missed)]);

    // Accepting plans the work again; the session stays in the history.
    await container.read(plannerProposalProvider.notifier).accept();
    await pumpEventQueue();
    expect(a.generated, 1);
    expect(container.read(plannerViewProvider).requireValue.sessions, [
      same(missed),
    ]);
  });

  test('a session missed days ago is still detected', () async {
    a.sessions = [_session('old', _now.subtract(const Duration(days: 5)))];
    await start();
    expect(a.generated, 1);
  });

  test('a missed session without work left needs no new plan', () async {
    a.sessions = [_session('done', _now.subtract(const Duration(hours: 1)))];
    await start(remainingMinutes: 0);
    expect(a.generated, 0);
  });

  test('a session that ends while the app is open is detected', () async {
    a.sessions = [
      _session(
        'now',
        _now
            .subtract(const Duration(minutes: 30))
            .add(const Duration(milliseconds: 80)),
      ),
    ];
    await start();
    expect(a.generated, 0);
    clock.value = _now.add(const Duration(seconds: 1));
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await pumpEventQueue();
    expect(a.generated, 1);
  });

  test(
    'TC-13 a timer finish saved twice makes one log, one proposal',
    () async {
      final container = await start();
      final logs = FakeStudyLogRepository();
      final log = StudyLog(
        id: 'focus-1',
        taskId: 't1',
        courseId: 'c1',
        studiedAt: _now,
        actualMinutes: 25,
        method: StudyLogMethod.timer,
        createdAt: _now,
      );
      // The study-log transaction raises the revision only for a new log.
      for (var i = 0; i < 2; i++) {
        if (await logs.recordStudySession(log) ==
            StudyLogWriteResult.recorded) {
          a.bumpInput();
        }
        await pumpEventQueue();
      }
      expect(logs.values, hasLength(1));
      expect(a.generated, 1);
      expect(proposal(container), isNotNull);
    },
  );

  test('signing out during a review does not stop replanning for B', () async {
    final container = await start();
    container.read(adaptiveReplanProvider.notifier).startReview();
    container.read(_accountProvider.notifier).switchTo('student-b');
    await pumpEventQueue();
    b.bumpInput();
    await pumpEventQueue();
    expect(b.generated, 1);
  });

  test('a replan started for A never reaches B', () async {
    final container = await start();
    a.gate = Completer<void>();
    a.bumpInput();
    await pumpEventQueue();
    expect(a.generated, 1);

    container.read(_accountProvider.notifier).switchTo('student-b');
    await pumpEventQueue();
    a.gate!.complete();
    await pumpEventQueue();
    expect(proposal(container), isNull);
    expect(b.generated, 0);

    // The same revisions in B are B's own change.
    b.bumpInput();
    await pumpEventQueue();
    expect(b.generated, 1);
    expect(a.generated, 1);
  });
}
