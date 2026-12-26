import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/features/calendar/providers/calendar_providers.dart';
import 'package:studyflow/features/planner/data/firebase_planner_repository.dart';
import 'package:studyflow/features/planner/domain/plan_result.dart';
import 'package:studyflow/features/planner/domain/planner_repository.dart';
import 'package:studyflow/features/planner/domain/time_slot.dart';
import 'package:studyflow/features/planner/providers/planner_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/model_fixtures.dart';

class _Account extends Notifier<String?> {
  @override
  String? build() => 'student-a';
  void switchTo(String? uid) => state = uid;
}

final _accountProvider = NotifierProvider<_Account, String?>(_Account.new);

class _FakePlanner implements PlannerProposalRepository {
  _FakePlanner({this.sessionId = 's'});
  final String sessionId;
  Completer<void>? generationGate;
  Completer<void>? acceptanceGate;
  Completer<void>? moveGate;
  Completer<void>? unpinGate;
  int unpins = 0;
  int unpinCalls = 0;
  StreamController<List<StudySession>>? sessionStream;
  int acceptanceCalls = 0;
  var revision = 1;
  var accepted = 0;
  var moves = 0;
  bool refuseMove = false;
  PlannerSessionWindow? lastWindow;
  late final session = StudySession(
    id: sessionId,
    taskId: 't',
    courseId: 'c',
    startAt: DateTime.utc(2026, 12, 14, 11),
    endAt: DateTime.utc(2026, 12, 14, 11, 30),
    plannedMinutes: 30,
    status: SessionStatus.planned,
    isPinned: false,
    planRevision: 1,
  );

  @override
  Future<PlanProposal> generateProposal() async {
    await generationGate?.future;
    return PlanProposal(
      result: const PlanResult(),
      basedOnInputRevision: revision,
      basedOnPlanRevision: accepted,
      generatedAt: DateTime.utc(2026, 12, 14),
    );
  }

  @override
  Future<void> acceptPlan(PlanProposal proposal) async {
    acceptanceCalls++;
    await acceptanceGate?.future;
    if (proposal.basedOnInputRevision != revision ||
        proposal.basedOnPlanRevision != accepted) {
      throw const StaleProposalException('Stale');
    }
    accepted++;
  }

  @override
  Future<void> moveSession({
    required String sessionId,
    required TimeSlot newSlot,
  }) async {
    await moveGate?.future;
    if (refuseMove) throw const InvalidMoveException('Conflict');
    moves++;
    revision++;
  }

  @override
  Future<void> unpinSession({required String sessionId}) async {
    unpinCalls++;
    await unpinGate?.future;
    unpins++;
    revision++;
  }

  @override
  Stream<PlannerState> watchPlannerState() => Stream.value(
    PlannerState(
      planRevision: accepted,
      inputRevision: revision,
      generatedFromInputRevision: 0,
    ),
  );
  @override
  Stream<List<StudySession>> watchSessions({
    required DateTime from,
    required DateTime to,
  }) {
    lastWindow = (from: from, to: to);
    return sessionStream?.stream ?? Stream.value([session]);
  }
}

void main() {
  late _FakePlanner fake;
  late ProviderContainer container;
  setUp(() {
    fake = _FakePlanner();
    container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('student-a'),
        plannerRepositoryFactoryProvider.overrideWithValue((uid) {
          expect(uid, 'student-a');
          return fake;
        }),
      ],
    );
    container.listen(plannerProposalProvider, (_, _) {});
  });
  tearDown(() => container.dispose());

  test(
    'signed-out calendar returns no sessions without opening a repository',
    () async {
      final signedOut = ProviderContainer(
        overrides: [
          currentUidProvider.overrideWithValue(null),
          plannerRepositoryFactoryProvider.overrideWithValue(
            (_) => throw StateError('Unexpected repository access'),
          ),
        ],
      );
      addTearDown(signedOut.dispose);
      final provider = calendarSessionsProvider(
        sessionWindowFor(LocalDate(2026, 12, 14)),
      );
      final listener = signedOut.listen(provider, (_, _) {});
      addTearDown(listener.close);
      expect(listener.read().requireValue, isEmpty);
    },
  );

  test('rapid double accept invokes repository only once', () async {
    final controller = container.read(plannerProposalProvider.notifier);
    await controller.generate();
    fake.acceptanceGate = Completer<void>();
    final first = controller.accept();
    expect(await controller.accept(), isFalse);
    expect(fake.acceptanceCalls, 1);
    fake.acceptanceGate!.complete();
    expect(await first, isTrue);
    expect(fake.accepted, 1);
  });

  ProviderContainer switching(_FakePlanner a, _FakePlanner b) {
    final scoped = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWith((ref) => ref.watch(_accountProvider)),
        plannerRepositoryFactoryProvider.overrideWithValue(
          (uid) => uid == 'student-a' ? a : b,
        ),
        calendarTimeZoneProvider.overrideWithValue(
          const AsyncData('Africa/Cairo'),
        ),
        coursesProvider.overrideWithValue(AsyncData([buildCourse(id: 'c')])),
        visibleClassesProvider.overrideWithValue(const AsyncData([])),
        tasksProvider.overrideWithValue(const AsyncData([])),
        calendarOverridesProvider.overrideWith((ref, _) => const AsyncData([])),
      ],
    );
    scoped.listen(plannerProposalProvider, (_, _) {});
    addTearDown(scoped.dispose);
    return scoped;
  }

  test('account switch during generation ignores old result', () async {
    final a = _FakePlanner()..generationGate = Completer<void>();
    final b = _FakePlanner()..revision = 8;
    final scoped = switching(a, b);
    final old = scoped.read(plannerProposalProvider.notifier).generate();
    scoped.read(_accountProvider.notifier).switchTo('student-b');
    await scoped.pump();
    expect(scoped.read(plannerProposalProvider).requireValue, isNull);
    final controller = scoped.read(plannerProposalProvider.notifier);
    expect(await controller.generate(), isTrue);
    final current = scoped.read(plannerProposalProvider).requireValue;
    expect(current?.basedOnInputRevision, 8);
    a.generationGate!.complete();
    expect(await old, isFalse);
    expect(scoped.read(plannerProposalProvider).requireValue, same(current));
  });

  test('account switch during acceptance cannot clear new proposal', () async {
    final a = _FakePlanner()..acceptanceGate = Completer<void>();
    final b = _FakePlanner()..revision = 8;
    final scoped = switching(a, b);
    final controller = scoped.read(plannerProposalProvider.notifier);
    await controller.generate();
    final old = controller.accept();
    expect(a.acceptanceCalls, 1);
    scoped.read(_accountProvider.notifier).switchTo('student-b');
    await scoped.pump();
    final newController = scoped.read(plannerProposalProvider.notifier);
    await newController.generate();
    final current = scoped.read(plannerProposalProvider).requireValue;
    expect(current?.basedOnInputRevision, 8);
    a.acceptanceGate!.complete();
    expect(await old, isFalse);
    expect(scoped.read(plannerProposalProvider).requireValue, same(current));
    expect(a.accepted, 1);
    expect(b.accepted, 0);
  });

  test(
    'old account calendar sessions never render in new account while loading',
    () async {
      TimeZoneBootstrap.initialize();
      final a = _FakePlanner(sessionId: 'old-account')
        ..sessionStream = StreamController<List<StudySession>>();
      final b = _FakePlanner(sessionId: 'new-account')
        ..sessionStream = StreamController<List<StudySession>>();
      addTearDown(() async {
        await a.sessionStream!.close();
        await b.sessionStream!.close();
      });
      final scoped = switching(a, b);
      final week = LocalDate(2026, 12, 14);
      final calendar = calendarWeekProvider(week);
      final sessionProvider = calendarSessionsProvider(sessionWindowFor(week));
      scoped.listen(calendar, (_, _) {});
      scoped.listen(sessionProvider, (_, _) {});
      a.sessionStream!.add([a.session]);
      await pumpEventQueue();
      await scoped.pump();
      expect(
        scoped
            .read(calendar)
            .requireValue
            .expand((d) => d.events)
            .map((e) => e.sourceId),
        contains('old-account'),
      );
      scoped.read(_accountProvider.notifier).switchTo('student-b');
      await scoped.pump();
      expect(scoped.read(calendar).isLoading, isTrue);
      expect(scoped.read(calendar).value, isNull);
      expect(a.sessionStream!.hasListener, isFalse);
      b.sessionStream!.add([b.session]);
      await pumpEventQueue();
      await scoped.pump();
      final ids = scoped
          .read(calendar)
          .requireValue
          .expand((d) => d.events)
          .map((e) => e.sourceId);
      expect(ids, contains('new-account'));
      expect(ids, isNot(contains('old-account')));
    },
  );

  for (final fail in [false, true]) {
    test('late move after A to B to A is dropped (failure: $fail)', () async {
      final a = _FakePlanner()..moveGate = Completer<void>();
      final b = _FakePlanner()..revision = 8;
      final scoped = switching(a, b);
      final pending = scoped
          .read(plannerProposalProvider.notifier)
          .moveSession(
            sessionId: 's',
            newSlot: TimeSlot(
              DateTime.utc(2026, 12, 14, 15),
              DateTime.utc(2026, 12, 14, 15, 30),
            ),
          );
      scoped.read(_accountProvider.notifier).switchTo('student-b');
      await scoped.pump();
      await scoped.read(plannerProposalProvider.notifier).generate();
      scoped.read(_accountProvider.notifier).switchTo('student-a');
      await scoped.pump();
      await scoped.read(plannerProposalProvider.notifier).generate();
      final current = scoped.read(plannerProposalProvider).requireValue;
      fail
          ? a.moveGate!.completeError(StateError('late'))
          : a.moveGate!.complete();
      expect(await pending, isFalse);
      expect(scoped.read(plannerProposalProvider).requireValue, same(current));
      expect(a.moves, fail ? 0 : 1);
      expect(b.moves, 0);
    });
  }

  test('SFP-50 duplicate unpin taps call the repository once', () async {
    fake.unpinGate = Completer<void>();
    final controller = container.read(plannerProposalProvider.notifier);
    final pending = controller.unpinSession(sessionId: 's');
    expect(await controller.unpinSession(sessionId: 's'), isFalse);
    expect(fake.unpinCalls, 1);
    fake.unpinGate!.complete();
    expect(await pending, isTrue);
    expect(fake.unpins, 1);
    expect(container.read(plannerProposalProvider).requireValue, isNull);
  });

  for (final fail in [false, true]) {
    test('SFP-50 late unpin after A-B-A is dropped (failure: $fail)', () async {
      final a = _FakePlanner()..unpinGate = Completer<void>();
      final b = _FakePlanner()..revision = 8;
      final scoped = switching(a, b);
      final pending = scoped
          .read(plannerProposalProvider.notifier)
          .unpinSession(sessionId: 's');
      scoped.read(_accountProvider.notifier).switchTo('student-b');
      await scoped.pump();
      await scoped.read(plannerProposalProvider.notifier).generate();
      scoped.read(_accountProvider.notifier).switchTo('student-a');
      await scoped.pump();
      await scoped.read(plannerProposalProvider.notifier).generate();
      final current = scoped.read(plannerProposalProvider).requireValue;
      fail
          ? a.unpinGate!.completeError(StateError('late'))
          : a.unpinGate!.complete();
      expect(await pending, isFalse);
      expect(scoped.read(plannerProposalProvider).requireValue, same(current));
      expect(a.unpinCalls, 1);
      expect(a.unpins, fail ? 0 : 1);
      expect(b.unpinCalls, 0);
    });
  }

  test('SFP-50 late unpin result after logout is ignored', () async {
    final a = _FakePlanner()..unpinGate = Completer<void>();
    final b = _FakePlanner();
    final scoped = switching(a, b);
    final pending = scoped
        .read(plannerProposalProvider.notifier)
        .unpinSession(sessionId: 's');
    scoped.read(_accountProvider.notifier).switchTo(null);
    await scoped.pump();
    a.unpinGate!.complete();
    expect(await pending, isFalse);
    expect(scoped.read(plannerProposalProvider).requireValue, isNull);
    expect(b.unpinCalls, 0);
  });

  test('TC-12 reject clears transient proposal only', () async {
    final controller = container.read(plannerProposalProvider.notifier);
    expect(await controller.generate(), isTrue);
    expect(container.read(plannerProposalProvider).requireValue, isNotNull);
    controller.reject();
    expect(container.read(plannerProposalProvider).requireValue, isNull);
    expect(fake.accepted, 0);
    expect(fake.revision, 1);
  });

  test('TC-16 provider surfaces stale failure without accepting', () async {
    final controller = container.read(plannerProposalProvider.notifier);
    await controller.generate();
    fake.revision++;
    expect(await controller.accept(), isFalse);
    expect(
      container.read(plannerProposalProvider).error,
      isA<StaleProposalException>(),
    );
    expect(fake.accepted, 0);
  });

  test(
    'explicit accept, move success and rejected move surface correctly',
    () async {
      final controller = container.read(plannerProposalProvider.notifier);
      await controller.generate();
      expect(await controller.accept(), isTrue);
      expect(fake.accepted, 1);
      final slot = TimeSlot(
        DateTime.utc(2026, 12, 14, 15),
        DateTime.utc(2026, 12, 14, 15, 30),
      );
      expect(
        await controller.moveSession(sessionId: 's', newSlot: slot),
        isTrue,
      );
      expect(fake.moves, 1);
      fake.refuseMove = true;
      expect(
        await controller.moveSession(sessionId: 's', newSlot: slot),
        isFalse,
      );
      expect(
        container.read(plannerProposalProvider).error,
        isA<InvalidMoveException>(),
      );
      expect(fake.revision, 2);
    },
  );

  test(
    'calendar existing UTC window delegates to scoped planner repository',
    () async {
      final window = sessionWindowFor(LocalDate(2026, 12, 14));
      final listener = container.listen(
        calendarSessionsProvider(window),
        (_, _) {},
      );
      addTearDown(listener.close);
      await pumpEventQueue();
      expect(container.read(calendarSessionsProvider(window)).requireValue, [
        fake.session,
      ]);
      expect(fake.lastWindow, window);
      final stateListener = container.listen(plannerStateProvider, (_, _) {});
      addTearDown(stateListener.close);
      await pumpEventQueue();
      expect(
        container.read(plannerStateProvider).requireValue.inputRevision,
        1,
      );
    },
  );
}
