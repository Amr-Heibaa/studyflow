// SF-025 (SFP-29): S16 planner, S17 proposal review and S18 session details,
// driven by in-memory fakes. No Firebase.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/planner/data/firebase_planner_repository.dart';
import 'package:studyflow/features/planner/domain/plan_diff.dart';
import 'package:studyflow/features/planner/domain/plan_result.dart';
import 'package:studyflow/features/planner/domain/planner_repository.dart';
import 'package:studyflow/features/planner/domain/time_slot.dart';
import 'package:studyflow/features/planner/presentation/screens/plan_review_screen.dart';
import 'package:studyflow/features/planner/presentation/screens/planner_screen.dart';
import 'package:studyflow/features/planner/presentation/screens/session_details_screen.dart';
import 'package:studyflow/features/planner/providers/planner_providers.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/features/settings/providers/settings_providers.dart';
import 'package:studyflow/features/study_tracking/presentation/screens/focus_timer_screen.dart';
import 'package:studyflow/features/study_tracking/presentation/screens/manual_study_log_screen.dart';
import 'package:studyflow/features/study_tracking/providers/study_tracking_providers.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/calendar_fake_repositories.dart';
import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';
import '../study_tracking/fake_study_log_repository.dart';

/// Monday 2026-12-14 08:00 UTC = 10:00 in Cairo (UTC+2).
final _now = DateTime.utc(2026, 12, 14, 8);

StudySession _session(
  String id, {
  int day = 14,
  int utcHour = 14,
  bool isPinned = false,
}) => StudySession(
  id: id,
  taskId: 't1',
  courseId: 'c1',
  startAt: DateTime.utc(2026, 12, day, utcHour),
  endAt: DateTime.utc(2026, 12, day, utcHour, 50),
  plannedMinutes: 50,
  status: SessionStatus.planned,
  isPinned: isPinned,
  planRevision: 1,
);

/// A proposed 50-minute session at a Cairo wall-clock hour.
ProposedSession _proposed(int day, int hour) => ProposedSession(
  taskId: 't1',
  courseId: 'c1',
  slot: TimeSlot(
    DateTime.utc(2026, 12, day, hour),
    DateTime.utc(2026, 12, day, hour, 50),
  ),
);

class _Planner implements PlannerProposalRepository {
  _Planner({this.sessions = const []});

  List<StudySession> sessions;
  PlanResult result = const PlanResult();
  Exception? acceptError;
  Exception? moveError;
  Completer<void>? saving; // Holds accept and move until completed.
  int generated = 0;
  int accepted = 0;
  TimeSlot? movedTo;

  @override
  Future<PlanProposal> generateProposal() async {
    generated++;
    return PlanProposal(
      result: result,
      basedOnInputRevision: 1,
      basedOnPlanRevision: 1,
      generatedAt: _now,
    );
  }

  @override
  Future<void> acceptPlan(PlanProposal proposal) async {
    await saving?.future;
    if (acceptError case final error?) throw error;
    accepted++;
  }

  @override
  Future<void> moveSession({
    required String sessionId,
    required TimeSlot newSlot,
  }) async {
    await saving?.future;
    if (moveError case final error?) throw error;
    movedTo = newSlot;
  }

  @override
  Stream<PlannerState> watchPlannerState() => Stream.value(
    const PlannerState(
      planRevision: 1,
      inputRevision: 1,
      generatedFromInputRevision: 1,
    ),
  );

  @override
  Stream<List<StudySession>> watchSessions({
    required DateTime from,
    required DateTime to,
  }) => Stream.value(sessions);
}

Future<void> _pump(
  WidgetTester tester,
  _Planner planner, {
  bool hasAvailability = true,
  Brightness brightness = Brightness.light,
  List<Override> extra = const [],
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  final availability = FakeAvailabilityRepository(now: () => _now);
  if (hasAvailability) {
    await availability.updateWeekly(
      StudyAvailability(
        days: {
          DateTime.monday: [MinuteRange(960, 1200)],
        },
        updatedAt: _now,
      ),
    );
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUidProvider.overrideWithValue('student-1'),
        plannerRepositoryProvider.overrideWithValue(planner),
        plannerClockProvider.overrideWithValue(FixedClock(_now)),
        calendarClockProvider.overrideWithValue(FixedClock(_now)),
        studentRepositoryProvider.overrideWithValue(
          FakeStudentRepository(seed: buildStudentProfile()),
        ),
        settingsRepositoryProvider.overrideWithValue(
          FakeSettingsRepository(now: () => _now),
        ),
        availabilityRepositoryProvider.overrideWithValue(availability),
        courseRepositoryProvider.overrideWithValue(
          FakeCourseRepository(
            now: () => _now,
            seed: [buildCourse(id: 'c1')],
          ),
        ),
        taskRepositoryProvider.overrideWithValue(
          FakeTaskRepository(
            now: () => _now,
            seed: [
              buildAcademicTask(id: 't1')
                  .copyWith(courseId: 'c1', title: 'Lab report'),
            ],
          ),
        ),
        ...extra,
      ],
      child: MaterialApp(
        theme: brightness == Brightness.light
            ? AppTheme.light()
            : AppTheme.dark(),
        home: const PlannerScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// Saves with [key], presses Back while saving, then lets the save finish.
Future<void> _backWhileSaving(
  WidgetTester tester,
  _Planner planner,
  String key,
) async {
  final saving = planner.saving = Completer<void>();
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pump();
  await tester.binding.handlePopRoute();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  saving.complete();
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  group('S16 planner', () {
    for (final brightness in Brightness.values) {
      testWidgets('shows seven days from today (${brightness.name})', (
        tester,
      ) async {
        await _pump(
          tester,
          _Planner(sessions: [_session('s1'), _session('s2', day: 16)]),
          brightness: brightness,
        );
        for (var day = 14; day <= 20; day++) {
          expect(find.byKey(Key('plannerDay-2026-12-$day')), findsOneWidget);
        }
        // 14:00 UTC is 16:00 on the student's clock.
        expect(find.textContaining('16:00–16:50'), findsOneWidget);
        expect(find.byKey(const Key('plannerSession-s2')), findsNothing);

        await _tap(tester, 'plannerDay-2026-12-16');
        expect(find.byKey(const Key('plannerSession-s2')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('no availability blocks generation and says why', (
      tester,
    ) async {
      await _pump(tester, _Planner(), hasAvailability: false);
      expect(
        find.text('Add your study availability to generate a plan.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('plannerGenerate')), findsNothing);
      expect(find.byKey(const Key('plannerSetAvailability')), findsOneWidget);
      expect(find.text('No sessions on this day'), findsOneWidget);
    });
  });

  group('S17 review', () {
    _Planner withChanges() =>
        _Planner(sessions: [_session('s1'), _session('s2', day: 15)])
          ..result = PlanResult(
            sessions: [_proposed(14, 16), _proposed(16, 17), _proposed(17, 17)],
            warnings: const [
              PlanWarning(
                type: PlanWarningType.shortage,
                message: 'Not enough free time.',
              ),
            ],
            explanations: const {'t1': 'Due soon'},
          );

    testWidgets('compares the plans with reasons and warnings; accept saves', (
      tester,
    ) async {
      final planner = withChanges();
      await _pump(tester, planner);
      await _tap(tester, 'plannerGenerate');

      expect(find.byType(PlanReviewScreen), findsOneWidget);
      for (final kind in ['added', 'moved', 'kept']) {
        expect(
          tester.widget<Text>(find.byKey(Key('planCount-$kind'))).data,
          '1',
        );
      }
      expect(find.text('Not enough free time.'), findsOneWidget);
      expect(find.textContaining('Due soon'), findsNWidgets(2));
      expect(
        find.textContaining('Was Tue, Dec 15 · 16:00–16:50'),
        findsOneWidget,
      );
      expect(planner.accepted, 0);

      await _tap(tester, 'planAccept');
      expect(planner.accepted, 1);
      expect(find.byType(PlanReviewScreen), findsNothing);
    });

    testWidgets('TC-12 reject and back never save the proposal', (
      tester,
    ) async {
      final planner = withChanges();
      await _pump(tester, planner);

      await _tap(tester, 'plannerGenerate');
      await _tap(tester, 'planReject');
      expect(
        find.text('Proposal rejected. Your current plan is unchanged.'),
        findsOneWidget,
      );

      await _tap(tester, 'plannerGenerate');
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.byType(PlannerScreen), findsOneWidget);
      expect(find.byKey(const Key('plannerSession-s1')), findsOneWidget);
      expect(planner.accepted, 0);
    });

    testWidgets('Back while accepting waits for the save', (tester) async {
      final planner = withChanges();
      await _pump(tester, planner);
      await _tap(tester, 'plannerGenerate');
      await _backWhileSaving(tester, planner, 'planAccept');

      expect(planner.accepted, 1);
      expect(find.byType(PlannerScreen), findsOneWidget);
      expect(find.byType(PlanReviewScreen), findsNothing);
      expect(
        find.text('New plan accepted. Your history is kept.'),
        findsOneWidget,
      );
    });

    testWidgets('a stale proposal is explained and can be generated again', (
      tester,
    ) async {
      final planner = withChanges()
        ..acceptError = const StaleProposalException('The proposal is stale.');
      await _pump(tester, planner);
      await _tap(tester, 'plannerGenerate');
      await _tap(tester, 'planAccept');

      expect(find.text('The proposal is stale.'), findsOneWidget);
      expect(find.byKey(const Key('planAccept')), findsNothing);

      await tester.tap(find.text('Generate again'));
      await tester.pumpAndSettle();
      expect(planner.generated, 2);
      expect(find.byKey(const Key('planAccept')), findsOneWidget);
    });
  });

  group('S18 session details', () {
    testWidgets('an invalid move is refused with its reason', (tester) async {
      final planner = _Planner(sessions: [_session('s1')])
        ..moveError = const InvalidMoveException(
          'It overlaps one of your classes.',
        );
      await _pump(tester, planner);
      await _tap(tester, 'plannerSession-s1');
      await _tap(tester, 'sessionMove');
      await _tap(tester, 'moveSave');

      expect(find.text('It overlaps one of your classes.'), findsOneWidget);
      expect(find.byType(SessionDetailsScreen), findsOneWidget);
    });

    testWidgets('a move keeps the length and sends the local time', (
      tester,
    ) async {
      final planner = _Planner(sessions: [_session('s1')]);
      await _pump(tester, planner);
      await _tap(tester, 'plannerSession-s1');
      await _tap(tester, 'sessionMove');
      await _tap(tester, 'moveDay-2026-12-16');
      await _tap(tester, 'moveSave');

      expect(planner.movedTo!.start, DateTime.utc(2026, 12, 16, 16));
      expect(planner.movedTo!.end, DateTime.utc(2026, 12, 16, 16, 50));
      expect(find.byType(PlannerScreen), findsOneWidget);
      expect(planner.generated, 0);
    });

    testWidgets('Back while moving waits for the save', (tester) async {
      final planner = _Planner(sessions: [_session('s1')]);
      await _pump(tester, planner);
      await _tap(tester, 'plannerSession-s1');
      await _tap(tester, 'sessionMove');
      await _backWhileSaving(tester, planner, 'moveSave');

      expect(planner.movedTo, isNotNull);
      expect(find.byType(PlannerScreen), findsOneWidget);
      expect(find.byType(SessionDetailsScreen), findsNothing);
    });

    testWidgets('moving a pinned session opens a new proposal', (tester) async {
      final planner = _Planner(sessions: [_session('s1', isPinned: true)]);
      await _pump(tester, planner);
      await _tap(tester, 'plannerSession-s1');
      await _tap(tester, 'sessionMove');
      await _tap(tester, 'moveDay-2026-12-16');
      await _tap(tester, 'moveSave');

      expect(planner.generated, 1);
      expect(planner.accepted, 0);
      expect(find.byType(PlanReviewScreen), findsOneWidget);
    });

    testWidgets('opens the focus timer for the planned minutes', (
      tester,
    ) async {
      await _pump(tester, _Planner(sessions: [_session('s1')]));
      await _tap(tester, 'plannerSession-s1');
      await _tap(tester, 'sessionStartTimer');
      final timer = tester.widget<FocusTimerScreen>(
        find.byType(FocusTimerScreen),
      );
      expect(timer.taskId, 't1');
      expect(timer.targetMinutes, 50);
      expect(timer.remainingMinutes, buildAcademicTask().remainingMinutes);
      expect(timer.sessionId, 's1'); // SF-028: logged once, as this session
    });

    testWidgets('SF-028 logs the session by hand and closes S18', (
      tester,
    ) async {
      final logs = FakeStudyLogRepository();
      addTearDown(logs.close);
      await _pump(
        tester,
        _Planner(sessions: [_session('s1')]),
        extra: [
          studyTrackingClockProvider.overrideWithValue(FixedClock(_now)),
          studyLogRepositoryProvider.overrideWithValue(logs),
        ],
      );
      await _tap(tester, 'plannerSession-s1');
      await _tap(tester, 'sessionLogManually');
      final form = tester.widget<ManualStudyLogScreen>(
        find.byType(ManualStudyLogScreen),
      );
      expect(form.sessionId, 's1');
      expect(form.initialTaskId, 't1');
      expect(form.initialMinutes, 50);

      await tester.scrollUntilVisible(
        find.byKey(const Key('manualLogSaveButton')),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ManualStudyLogScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manualLogSaveButton')));
      await tester.pumpAndSettle();

      expect(logs.values.single.id, StudyLog.idForSession('s1'));
      expect(logs.values.single.actualMinutes, 50);
      expect(find.byType(SessionDetailsScreen), findsNothing);
      expect(find.byType(PlannerScreen), findsOneWidget);
      expect(find.text('Study time logged for this session.'), findsOneWidget);
    });

    testWidgets('a missed session cannot be moved or started', (tester) async {
      await _pump(tester, _Planner(sessions: [_session('s1', utcHour: 6)]));
      expect(find.text('0 min'), findsNWidgets(2)); // planned and completed
      await _tap(tester, 'plannerSession-s1');
      expect(find.text('Missed'), findsOneWidget);
      expect(find.byKey(const Key('sessionMove')), findsNothing);
      expect(find.byKey(const Key('sessionStartTimer')), findsNothing);
      // SF-028: time studied without the timer can still be logged.
      expect(find.byKey(const Key('sessionLogManually')), findsOneWidget);
    });
  });

  test('diffPlans frees sessions the proposal no longer needs', () {
    final slot = _proposed(14, 16).slot;
    final changes = diffPlans([(taskId: 't1', slot: slot)], const []);
    expect(changes.single.kind, PlanChangeKind.removed);
    expect(changes.single.slot, same(slot));
  });
}
