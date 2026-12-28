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
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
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

class _MutableClock implements Clock {
  _MutableClock(this.value);
  DateTime value;
  @override
  DateTime now() => value;
}

StudySession _session(
  String id, {
  int day = 14,
  int utcHour = 14,
  bool isPinned = false,
  SessionStatus status = SessionStatus.planned,
}) => StudySession(
  id: id,
  taskId: 't1',
  courseId: 'c1',
  startAt: DateTime.utc(2026, 12, day, utcHour),
  endAt: DateTime.utc(2026, 12, day, utcHour, 50),
  plannedMinutes: 50,
  status: status,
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
  Exception? generateError;
  Exception? acceptError;
  Exception? moveError;
  Exception? unpinError;
  int unpinCalls = 0;
  final changes = StreamController<List<StudySession>>.broadcast();

  void publish(List<StudySession> value) {
    sessions = value;
    changes.add(value);
  }

  Completer<void>? saving; // Holds accept and move until completed.
  PlannerState state = const PlannerState(
    planRevision: 1,
    inputRevision: 1,
    generatedFromInputRevision: 1,
  );
  DateTime generatedAt = _now;
  int generated = 0;
  int accepted = 0;
  TimeSlot? movedTo;

  @override
  Future<PlanProposal> generateProposal() async {
    generated++;
    if (generateError case final error?) throw error;
    return PlanProposal(
      result: result,
      basedOnInputRevision: 1,
      basedOnPlanRevision: 1,
      generatedAt: generatedAt,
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
  Future<void> unpinSession({required String sessionId}) async {
    unpinCalls++;
    await saving?.future;
    if (unpinError case final error?) throw error;
    publish([
      for (final session in sessions)
        if (session.id == sessionId)
          StudySession(
            id: session.id,
            taskId: session.taskId,
            courseId: session.courseId,
            startAt: session.startAt,
            endAt: session.endAt,
            plannedMinutes: session.plannedMinutes,
            status: session.status,
            isPinned: false,
            planRevision: session.planRevision,
          )
        else
          session,
    ]);
  }

  @override
  Stream<PlannerState> watchPlannerState() => Stream.value(state);

  @override
  Stream<List<StudySession>> watchSessions({
    required DateTime from,
    required DateTime to,
  }) => Stream.multi((controller) {
    // Like Firestore, only sessions that start inside the window.
    void add(List<StudySession> all) => controller.add([
      for (final session in all)
        if (!session.startAt.isBefore(from) && session.startAt.isBefore(to))
          session,
    ]);
    add(sessions);
    final subscription = changes.stream.listen(
      add,
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
  });
}

Future<void> _pump(
  WidgetTester tester,
  _Planner planner, {
  bool hasAvailability = true,
  Brightness brightness = Brightness.light,
  Clock? clock,
  FakeStudyLogRepository? logs,
  bool isCourseArchived = false,
  AcademicTask Function(AcademicTask task)? taskEdit,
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
        plannerClockProvider.overrideWithValue(clock ?? FixedClock(_now)),
        calendarClockProvider.overrideWithValue(FixedClock(_now)),
        studentRepositoryProvider.overrideWithValue(
          FakeStudentRepository(seed: buildStudentProfile()),
        ),
        settingsRepositoryProvider.overrideWithValue(
          FakeSettingsRepository(now: () => _now),
        ),
        availabilityRepositoryProvider.overrideWithValue(availability),
        classRepositoryProvider.overrideWithValue(FakeClassRepository()),
        studyLogRepositoryProvider.overrideWithValue(
          logs ?? FakeStudyLogRepository(),
        ),
        courseRepositoryProvider.overrideWithValue(
          FakeCourseRepository(
            now: () => _now,
            seed: [
              buildCourse(id: 'c1').copyWith(
                isArchived: isCourseArchived,
                archivedAt: isCourseArchived ? _now : null,
              ),
              buildCourse(id: 'c2').copyWith(name: 'Other course'),
            ],
          ),
        ),
        taskRepositoryProvider.overrideWithValue(
          FakeTaskRepository(
            now: () => _now,
            seed: [
              (taskEdit ?? (task) => task)(
                buildAcademicTask(id: 't1').copyWith(
                  courseId: 'c1',
                  title: 'Lab report',
                  deadline: _now.add(const Duration(days: 10)),
                ),
              ),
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

/// Puts the app in the background and opens it again.
Future<void> _leaveAndReturn(WidgetTester tester) async {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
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

      expect(find.text('No plan was accepted'), findsOneWidget);
      expect(find.text('The proposal is stale.'), findsOneWidget);
      expect(find.byKey(const Key('planAccept')), findsNothing);

      await tester.tap(find.text('Generate again'));
      await tester.pumpAndSettle();
      expect(planner.generated, 2);
      expect(find.byKey(const Key('planAccept')), findsOneWidget);
    });

    testWidgets('a failed generation is not called a failed accept', (
      tester,
    ) async {
      final planner = withChanges()..generateError = Exception('offline');
      await _pump(tester, planner);
      await _tap(tester, 'plannerGenerate');

      expect(find.text('Could not generate a plan'), findsOneWidget);
      expect(find.text('No plan was accepted'), findsNothing);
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

    testWidgets('a move to another day never says the session is gone', (
      tester,
    ) async {
      final gone = find.text('This session is no longer available.');
      final planner = _Planner(sessions: [_session('s1')])
        ..saving = Completer<void>();
      await _pump(tester, planner);
      await _tap(tester, 'plannerSession-s1');
      await _tap(tester, 'sessionMove');
      await _tap(tester, 'moveDay-2026-12-16');
      final save = find.byKey(const Key('moveSave'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pump();

      // The stream can show the new day before the save returns.
      planner.publish([_session('s1', day: 16, isPinned: true)]);
      await tester.pump();
      await tester.pump();
      expect(gone, findsNothing);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);

      planner.saving!.complete();
      while (tester.binding.hasScheduledFrame) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(gone, findsNothing); // Also while the screen closes.
        if (find.byType(SessionDetailsScreen).evaluate().isEmpty) break;
      }
      await tester.pumpAndSettle();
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

    testWidgets('SFP-50 unpin updates pin reactively without replanning', (
      tester,
    ) async {
      final planner = _Planner(sessions: [_session('s1', isPinned: true)]);
      await _pump(tester, planner);
      await _tap(tester, 'plannerSession-s1');
      expect(find.text('Pinned'), findsOneWidget);
      final start = planner.sessions.single.startAt;
      await _tap(tester, 'sessionUnpin');
      expect(find.byType(SessionDetailsScreen), findsOneWidget);
      expect(find.text('Not pinned'), findsOneWidget);
      expect(find.byKey(const Key('sessionUnpin')), findsNothing);
      expect(planner.sessions.single.startAt, start);
      expect(planner.generated, 0);
      expect(planner.unpinCalls, 1);
    });

    testWidgets('SFP-50 unpin failure keeps pin and explains reason', (
      tester,
    ) async {
      final planner = _Planner(sessions: [_session('s1', isPinned: true)])
        ..unpinError = const InvalidUnpinException('No longer eligible.');
      await _pump(tester, planner, brightness: Brightness.dark);
      await _tap(tester, 'plannerSession-s1');
      await _tap(tester, 'sessionUnpin');
      expect(find.text('No longer eligible.'), findsOneWidget);
      expect(find.text('Pinned'), findsOneWidget);
      expect(find.byKey(const Key('sessionUnpin')), findsOneWidget);
      expect(planner.generated, 0);
    });

    testWidgets('SFP-50 saving disables duplicate submission and Back', (
      tester,
    ) async {
      final planner = _Planner(sessions: [_session('s1', isPinned: true)])
        ..saving = Completer<void>();
      await _pump(tester, planner);
      await _tap(tester, 'plannerSession-s1');
      final unpin = find.byKey(const Key('sessionUnpin'));
      await tester.ensureVisible(unpin);
      await tester.tap(unpin);
      await tester.pump();
      expect(tester.widget<OutlinedButton>(unpin).onPressed, isNull);
      expect(find.text('Unpinning...'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(SessionDetailsScreen), findsOneWidget);
      expect(planner.unpinCalls, 1);
      planner.saving!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Not pinned'), findsOneWidget);
      expect(planner.generated, 0);
    });

    testWidgets('SFP-50 ineligible sessions hide unpin action', (tester) async {
      final planner = _Planner(
        sessions: [_session('s1', isPinned: true, utcHour: 8)],
      );
      await _pump(tester, planner);
      await _tap(tester, 'plannerSession-s1');
      expect(find.text('Pinned'), findsOneWidget);
      expect(find.byKey(const Key('sessionUnpin')), findsNothing);
    });

    testWidgets('SFP-50 unpin expires at exact start while details stay open', (
      tester,
    ) async {
      final clock = _MutableClock(_now.subtract(const Duration(seconds: 30)));
      final planner = _Planner(
        sessions: [_session('s1', isPinned: true, utcHour: 8)],
      );
      await _pump(tester, planner, clock: clock);
      await _tap(tester, 'plannerSession-s1');
      expect(find.byKey(const Key('sessionUnpin')), findsOneWidget);
      clock.value = _now;
      await tester.pump(const Duration(seconds: 30));
      expect(find.byKey(const Key('sessionUnpin')), findsNothing);
      expect(find.text('Pinned'), findsOneWidget);
      expect(planner.unpinCalls, 0);
    });

    testWidgets('SFP-50 live status changes remove the unpin action', (
      tester,
    ) async {
      final planner = _Planner(sessions: [_session('s1', isPinned: true)]);
      await _pump(tester, planner);
      await _tap(tester, 'plannerSession-s1');
      expect(find.byKey(const Key('sessionUnpin')), findsOneWidget);
      planner.publish([
        _session('s1', isPinned: true, status: SessionStatus.completed),
      ]);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sessionUnpin')), findsNothing);
      expect(find.text('Done'), findsOneWidget);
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

    testWidgets('SFP-38 the timer names the course that gets the log', (
      tester,
    ) async {
      await _pump(
        tester,
        _Planner(sessions: [_session('s1')]),
        taskEdit: (task) => task.copyWith(courseId: 'c2'),
      );
      await _tap(tester, 'plannerSession-s1');
      await _tap(tester, 'sessionStartTimer');
      final timer = tester.widget<FocusTimerScreen>(
        find.byType(FocusTimerScreen),
      );
      expect(timer.courseId, 'c2');
      expect(timer.courseName, 'Other course');
    });

    testWidgets('SF-028 logs the session by hand and closes S18', (
      tester,
    ) async {
      final logs = FakeStudyLogRepository();
      addTearDown(logs.close);
      await _pump(
        tester,
        _Planner(sessions: [_session('s1')]),
        logs: logs,
        extra: [studyTrackingClockProvider.overrideWithValue(FixedClock(_now))],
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

    // SFP-38: the repository refuses all of these moves (D-041).
    for (final (reason, isArchived, edit)
        in <(String, bool, AcademicTask Function(AcademicTask))>[
          (
            'task is completed',
            false,
            (task) => task.copyWith(
              status: AcademicTaskStatus.completed,
              completedAt: _now,
              remainingMinutes: 0,
            ),
          ),
          (
            'task moved to another course',
            false,
            (task) => task.copyWith(courseId: 'c2'),
          ),
          ('course is archived', true, (task) => task),
        ]) {
      testWidgets('SFP-38 Reschedule is not offered when the $reason', (
        tester,
      ) async {
        await _pump(
          tester,
          _Planner(sessions: [_session('s1')]),
          isCourseArchived: isArchived,
          taskEdit: edit,
        );
        await _tap(tester, 'plannerSession-s1');
        expect(find.byType(SessionDetailsScreen), findsOneWidget);
        expect(find.byKey(const Key('sessionMove')), findsNothing);
      });
    }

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

  group('SF-026 replanning', () {
    const changed = PlannerState(
      planRevision: 1,
      inputRevision: 2,
      generatedFromInputRevision: 1,
    );

    testWidgets('a ready proposal is offered, reviewed and can be rejected', (
      tester,
    ) async {
      final planner = _Planner(sessions: [_session('s1')])..state = changed;
      await _pump(tester, planner);
      expect(planner.generated, 1);
      expect(find.textContaining('A new plan is ready'), findsOneWidget);
      expect(find.text('Review new plan'), findsOneWidget);
      expect(find.byKey(const Key('plannerSession-s1')), findsOneWidget);

      await _tap(tester, 'plannerGenerate');
      expect(planner.generated, 1); // Opens the proposal that is waiting.
      await _tap(tester, 'planReject');
      expect(planner.generated, 1);
      expect(planner.accepted, 0);
      expect(find.text('Generate plan'), findsOneWidget);
      expect(find.byKey(const Key('plannerSession-s1')), findsOneWidget);
    });

    testWidgets('an old waiting proposal is made again before the review', (
      tester,
    ) async {
      final planner = _Planner()
        ..state = changed
        ..generatedAt = _now.subtract(const Duration(minutes: 2));
      await _pump(tester, planner);
      await _tap(tester, 'plannerGenerate');
      expect(planner.generated, 2);
    });

    testWidgets('a proposal that failed is tried again on resume', (
      tester,
    ) async {
      final planner = _Planner(sessions: [_session('s1')])
        ..state = changed
        ..generateError = Exception('offline');
      await _pump(tester, planner);
      expect(planner.generated, 1);
      expect(find.text('Generate plan'), findsOneWidget);

      planner.generateError = null;
      await _leaveAndReturn(tester);
      expect(planner.generated, 2);
      expect(find.text('Review new plan'), findsOneWidget);

      // A rejected proposal does not come back.
      await _tap(tester, 'plannerGenerate');
      await _tap(tester, 'planReject');
      await _leaveAndReturn(tester);
      expect(planner.generated, 2);
      expect(find.text('Generate plan'), findsOneWidget);
    });

    testWidgets('a missed session offers a new plan', (tester) async {
      final planner = _Planner(sessions: [_session('s1', utcHour: 6)]);
      await _pump(tester, planner);
      expect(find.textContaining('You missed a study session'), findsOneWidget);
      expect(find.text('Review new plan'), findsOneWidget);
    });

    testWidgets('a session that no longer fits is flagged with its reason', (
      tester,
    ) async {
      // 11:00 in Cairo; the student is only free from 16:00.
      await _pump(tester, _Planner(sessions: [_session('s1', utcHour: 9)]));
      expect(find.text('Conflict'), findsOneWidget);
      await _tap(tester, 'plannerSession-s1');
      expect(
        find.textContaining('It is outside your available study time.'),
        findsOneWidget,
      );
    });
  });

  test('diffPlans frees sessions the proposal no longer needs', () {
    final slot = _proposed(14, 16).slot;
    final changes = diffPlans([(taskId: 't1', slot: slot)], const []);
    expect(changes.single.kind, PlanChangeKind.removed);
    expect(changes.single.slot, same(slot));
  });
}
