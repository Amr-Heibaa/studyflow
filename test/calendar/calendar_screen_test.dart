// SF-016 (SFP-20): S13 Calendar day and week views, driven by in-memory
// fakes. No Firebase.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/planner/data/firebase_planner_repository.dart';
import 'package:studyflow/features/planner/presentation/screens/session_details_screen.dart';
import 'package:studyflow/features/planner/providers/planner_providers.dart';
import 'package:studyflow/features/calendar/presentation/screens/availability_override_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/calendar_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/class_form_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/timetable_screen.dart';
import 'package:studyflow/features/calendar/presentation/widgets/calendar_week_grid.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/calendar/providers/calendar_providers.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/features/tasks/presentation/screens/task_details_screen.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/calendar_fake_repositories.dart';
import '../models/calendar_fixtures.dart';
import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';

/// Monday 2026-12-14 08:00 UTC = 10:00 in Cairo.
final _now = DateTime.utc(2026, 12, 14, 8);

Course _course(String id, String code, {String color = '#635BDB'}) =>
    buildCourse(
      id: id,
      name: 'Course $code',
    ).copyWith(code: code, color: color);

AcademicTask _task(String id, String title, DateTime due) => buildAcademicTask(
  id: id,
  taskDeadline: due,
).copyWith(courseId: 'c1', title: title);

StudySession _session(String id, DateTime start, DateTime end) => StudySession(
  id: id,
  taskId: 't1',
  courseId: 'c1',
  startAt: start,
  endAt: end,
  plannedMinutes: end.difference(start).inMinutes,
  status: SessionStatus.planned,
  isPinned: false,
  planRevision: 1,
);

class _Clock implements Clock {
  DateTime time = _now;
  @override
  DateTime now() => time;
}

class _CalendarPlanner implements PlannerProposalRepository {
  _CalendarPlanner(this.env);
  final _Env env;
  @override
  Stream<List<StudySession>> watchSessions({
    required DateTime from,
    required DateTime to,
  }) {
    env.sessionWindows.add((from: from, to: to));
    if (env.failFirstSessionStream && env.sessionWindows.length == 1) {
      return Stream.error(StateError('offline'));
    }
    return Stream.value(env.sessions);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Env {
  _Env({
    String timeZone = 'Africa/Cairo',
    List<Course>? courses,
    List<TimetableClass> classes = const [],
    List<AcademicTask> tasks = const [],
    List<AvailabilityOverride> overrides = const [],
    this.sessions = const [],
    this.failFirstSessionStream = false,
  }) : profiles = FakeStudentRepository(
         seed: buildStudentProfile().copyWith(timeZone: timeZone),
       ),
       courses = FakeCourseRepository(
         now: () => _now,
         seed: courses ?? [_course('c1', 'CSC422'), _course('c2', 'CSC340')],
       ),
       classes = FakeClassRepository(seed: classes),
       tasks = FakeTaskRepository(now: () => _now, seed: tasks),
       availability = FakeAvailabilityRepository(
         now: () => _now,
         overrides: overrides,
       );

  final FakeStudentRepository profiles;
  final FakeCourseRepository courses;
  final FakeClassRepository classes;
  final FakeTaskRepository tasks;
  final FakeAvailabilityRepository availability;
  final List<StudySession> sessions;
  final bool failFirstSessionStream;
  final sessionWindows = <CalendarSessionWindow>[];
  final clock = _Clock();

  List<Override> get overrides => [
    studentRepositoryProvider.overrideWithValue(profiles),
    courseRepositoryProvider.overrideWithValue(courses),
    classRepositoryProvider.overrideWithValue(classes),
    taskRepositoryProvider.overrideWithValue(tasks),
    availabilityRepositoryProvider.overrideWithValue(availability),
    calendarClockProvider.overrideWithValue(clock),
    taskClockProvider.overrideWithValue(FixedClock(_now)),
    currentUidProvider.overrideWithValue('calendar-student'),
    plannerRepositoryProvider.overrideWithValue(_CalendarPlanner(this)),
  ];
}

Future<void> _pump(
  WidgetTester tester,
  _Env env, {
  bool disableRetry = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: env.overrides,
      retry: disableRetry ? (_, _) => null : null,
      child: MaterialApp(theme: AppTheme.light(), home: const CalendarScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _leaveAndComeBack(WidgetTester tester) {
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
}

Finder _event(String kind, String id) =>
    find.byKey(Key('calendarEvent-$kind-$id'));

_Env _busyMonday() => _Env(
  classes: [
    buildTimetableClass(
      id: 'k1',
      startMinute: 600,
      endMinute: 690,
      location: 'Room 204',
    ).copyWith(courseId: 'c1'),
  ],
  tasks: [
    // 21:59 UTC = 23:59 Monday in Cairo.
    _task('t1', 'Lab report', DateTime.utc(2026, 12, 14, 21, 59)),
  ],
  sessions: [
    _session(
      's1',
      DateTime.utc(2026, 12, 14, 14),
      DateTime.utc(2026, 12, 14, 15),
    ),
  ],
  overrides: [
    AvailabilityOverride(
      localDate: LocalDate(2026, 12, 14),
      blockedSlots: [MinuteRange(780, 840)],
      updatedAt: updatedAt,
    ),
  ],
);

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  group('day view', () {
    testWidgets('opens on today with every kind of entry in time order', (
      tester,
    ) async {
      await _pump(tester, _busyMonday());

      expect(find.text('Dec 14 – Dec 20, 2026 · this week'), findsOneWidget);
      expect(find.text('Monday, December 14'), findsOneWidget);
      expect(find.text('Today'), findsNothing);
      expect(find.byKey(const Key('calendarOverrideBanner')), findsOneWidget);
      expect(
        find.text('Busy times added for this day (date change).'),
        findsOneWidget,
      );

      expect(find.text('10:00–11:30'), findsOneWidget);
      expect(find.text('Course CSC422'), findsOneWidget);
      expect(find.text('Lecture · weekly · Room 204'), findsOneWidget);
      expect(find.text('13:00–14:00'), findsOneWidget);
      expect(find.text('Date change · Not available to study'), findsOneWidget);
      expect(find.text('16:00–17:00'), findsOneWidget);
      expect(find.text('Study session · CSC422'), findsOneWidget);
      expect(find.text('Due 23:59'), findsOneWidget);
      // The deadline and the study session for the same task.
      expect(find.text('Lab report'), findsNWidgets(2));
      expect(find.text('Deadline · Project · CSC422'), findsOneWidget);

      final order = [
        _event('academicClass', 'k1'),
        _event('busy', '2026-12-14@780'),
        _event('studySession', 's1'),
        _event('deadline', 't1'),
      ].map((f) => tester.getTopLeft(f).dy).toList();
      expect(order, [...order]..sort());
    });

    testWidgets('a new account shows the empty state', (tester) async {
      await _pump(tester, _Env());
      expect(find.text('Nothing scheduled'), findsOneWidget);
      expect(
        find.text('No classes, deadlines or study sessions on this day.'),
        findsOneWidget,
      );
    });

    testWidgets('picking another day shows that day', (tester) async {
      final env = _Env(
        classes: [
          buildTimetableClass(
            id: 'k2',
            dayOfWeek: DateTime.wednesday,
          ).copyWith(courseId: 'c2'),
        ],
      );
      await _pump(tester, env);
      expect(find.text('Course CSC340'), findsNothing);

      await _tap(tester, find.byKey(const Key('calendarDay-2026-12-16')));
      expect(find.text('Wednesday, December 16'), findsOneWidget);
      expect(find.text('Course CSC340'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);

      await _tap(tester, find.text('Today'));
      expect(find.text('Monday, December 14'), findsOneWidget);
    });

    testWidgets('a "not available" date change is shown as a banner', (
      tester,
    ) async {
      await _pump(
        tester,
        _Env(
          overrides: [
            AvailabilityOverride(
              localDate: LocalDate(2026, 12, 14),
              availableSlots: const [],
              updatedAt: updatedAt,
            ),
          ],
        ),
      );
      expect(
        find.text(
          'Not available to study this day (date change). '
          'No study sessions are planned.',
        ),
        findsOneWidget,
      );
      expect(find.text('Nothing scheduled'), findsNothing);
    });
  });

  testWidgets('MF-02 retry reconnects failed session stream for current week', (
    tester,
  ) async {
    final env = _Env(
      failFirstSessionStream: true,
      tasks: [_task('t1', 'Lab report', DateTime.utc(2026, 12, 14, 21, 59))],
      sessions: [
        _session(
          's1',
          DateTime.utc(2026, 12, 14, 14),
          DateTime.utc(2026, 12, 14, 15),
        ),
      ],
    );
    // Disable automatic retries so recovery must come from the button.
    await _pump(tester, env, disableRetry: true);
    expect(find.text('Could not load your calendar.'), findsOneWidget);
    expect(find.textContaining('offline'), findsNothing);
    expect(env.sessionWindows, hasLength(1));
    expect(_event('studySession', 's1'), findsNothing);
    final window = env.sessionWindows.single;

    await _tap(tester, find.text('Try again'));

    expect(env.sessionWindows, [window, window]);
    expect(find.text('Could not load your calendar.'), findsNothing);
    expect(_event('studySession', 's1'), findsOneWidget);
    expect(find.text('16:00–17:00'), findsOneWidget);
  });

  group('reactive updates', () {
    testWidgets('task and course changes update the calendar', (tester) async {
      final env = _Env(
        classes: [buildTimetableClass(id: 'k1').copyWith(courseId: 'c2')],
      );
      await _pump(tester, env);
      expect(find.text('Course CSC340'), findsOneWidget);

      await env.tasks.add(
        _task('t9', 'Quiz prep', DateTime.utc(2026, 12, 14, 16)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Quiz prep'), findsOneWidget);

      await env.tasks.complete('t9');
      await tester.pumpAndSettle();
      expect(find.text('Deadline · completed · CSC422'), findsOneWidget);

      await env.tasks.delete('t9');
      await tester.pumpAndSettle();
      expect(find.text('Quiz prep'), findsNothing);

      await env.courses.archive('c2');
      await tester.pumpAndSettle();
      expect(find.text('Course CSC340'), findsNothing);
      expect(find.text('Nothing scheduled'), findsOneWidget);
    });
  });

  group('time zone', () {
    testWidgets('deadlines are placed in the profile zone', (tester) async {
      // 22:30 UTC Sunday = 00:30 Monday in Cairo, still Sunday in UTC.
      final due = DateTime.utc(2026, 12, 13, 22, 30);
      await _pump(tester, _Env(tasks: [_task('t1', 'Essay', due)]));
      expect(find.text('Due 00:30'), findsOneWidget);

      await _pump(
        tester,
        _Env(timeZone: 'Etc/UTC', tasks: [_task('t1', 'Essay', due)]),
      );
      expect(find.text('Essay'), findsNothing);
      await _tap(tester, find.byKey(const Key('calendarPreviousWeek')));
      await _tap(tester, find.byKey(const Key('calendarDay-2026-12-13')));
      expect(find.text('Due 22:30'), findsOneWidget);
    });
  });

  group('week view', () {
    testWidgets('shows the grid; a day column opens the day view', (
      tester,
    ) async {
      await _pump(tester, _busyMonday());
      await _tap(tester, find.text('Week'));
      expect(find.byType(CalendarWeekGrid), findsOneWidget);
      expect(find.text('Lab report'), findsNothing);
      expect(
        find.bySemanticsLabel('Open Monday, December 14 in day view, 4 items'),
        findsOneWidget,
      );

      await _tap(tester, find.byKey(const Key('calendarWeekDay-2026-12-15')));
      expect(find.byType(CalendarWeekGrid), findsNothing);
      expect(find.text('Tuesday, December 15'), findsOneWidget);
    });

    testWidgets('next and previous change the week and the session window', (
      tester,
    ) async {
      final env = _Env();
      await _pump(tester, env);
      await _tap(tester, find.byKey(const Key('calendarNextWeek')));
      expect(find.text('Dec 21 – Dec 27, 2026'), findsOneWidget);
      expect(find.text('Monday, December 21'), findsOneWidget);

      await _tap(tester, find.byKey(const Key('calendarPreviousWeek')));
      await _tap(tester, find.byKey(const Key('calendarPreviousWeek')));
      expect(find.text('Dec 7 – Dec 13, 2026'), findsOneWidget);
      expect(
        env.sessionWindows.map((w) => w.from),
        containsAll([
          DateTime.utc(2026, 12, 13),
          DateTime.utc(2026, 12, 20),
          DateTime.utc(2026, 12, 6),
        ]),
      );
    });
  });

  group('details and navigation', () {
    testWidgets('a class opens its edit form', (tester) async {
      await _pump(tester, _busyMonday());
      await _tap(tester, _event('academicClass', 'k1'));
      expect(find.byType(ClassFormScreen), findsOneWidget);
      expect(find.text('Edit academic class'), findsOneWidget);
    });

    testWidgets('a deadline opens the task details', (tester) async {
      await _pump(tester, _busyMonday());
      await _tap(tester, _event('deadline', 't1'));
      expect(find.byType(TaskDetailsScreen), findsOneWidget);
    });

    testWidgets('a busy period opens its date change', (tester) async {
      await _pump(tester, _busyMonday());
      await _tap(tester, _event('busy', '2026-12-14@780'));
      expect(find.byType(AvailabilityOverrideScreen), findsOneWidget);
    });

    testWidgets('a study session shows its details', (tester) async {
      await _pump(tester, _busyMonday());
      await _tap(tester, _event('studySession', 's1'));
      expect(find.byType(SessionDetailsScreen), findsOneWidget);
    });

    testWidgets('app bar opens the timetable, availability and class form', (
      tester,
    ) async {
      await _pump(tester, _Env());
      await _tap(tester, find.byTooltip('Timetable'));
      expect(find.byType(TimetableScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await _tap(tester, find.byTooltip('Add class'));
      expect(find.byType(ClassFormScreen), findsOneWidget);
      expect(
        find.text(
          'Repeats every Monday for the semester. Edits apply to every week.',
        ),
        findsOneWidget,
      );
    });
  });

  // SFP-34 (SF-030): nothing in the data changes, only time passes.
  group('missed and overdue', () {
    Future<_Env> open(WidgetTester tester) async {
      final env = _busyMonday(); // Session until 15:00, deadline 21:59 UTC.
      await _pump(tester, env);
      expect(find.text('Study · missed'), findsNothing);
      expect(find.textContaining('Overdue'), findsNothing);
      return env;
    }

    Finder within(Finder event, String text) =>
        find.descendant(of: event, matching: find.textContaining(text));

    testWidgets('appear at their time while the calendar is open', (
      tester,
    ) async {
      final env = await open(tester);
      Future<void> passTo(DateTime time) async {
        final wait = time.difference(env.clock.time);
        env.clock.time = time;
        await tester.pump(wait);
        await tester.pump();
      }

      await passTo(DateTime.utc(2026, 12, 14, 14, 59));
      expect(within(_event('studySession', 's1'), 'missed'), findsNothing);
      await passTo(DateTime.utc(2026, 12, 14, 15));
      expect(within(_event('studySession', 's1'), 'missed'), findsOneWidget);
      // At the deadline itself the task is not overdue (D-025).
      await passTo(DateTime.utc(2026, 12, 14, 21, 59));
      expect(within(_event('deadline', 't1'), 'verdue'), findsNothing);
      await passTo(DateTime.utc(2026, 12, 14, 21, 59, 0, 1));
      expect(within(_event('deadline', 't1'), 'verdue'), findsOneWidget);
    });

    testWidgets('appear when the student comes back to the app', (
      tester,
    ) async {
      final env = await open(tester);
      // The phone slept, so no timer ran.
      env.clock.time = DateTime.utc(2026, 12, 14, 21, 59, 30);
      _leaveAndComeBack(tester);
      await tester.pumpAndSettle();
      expect(within(_event('studySession', 's1'), 'missed'), findsOneWidget);
      expect(within(_event('deadline', 't1'), 'verdue'), findsOneWidget);
    });
  });

  // SFP-42 (SF-038): only time passes, or the phone is set to another zone.
  group('a new day', () {
    Future<void> passTo(WidgetTester tester, _Env env, DateTime time) async {
      final wait = time.difference(env.clock.time);
      env.clock.time = time;
      await tester.pump(wait);
      await tester.pumpAndSettle();
    }

    testWidgets('starts at the midnight of the student while the calendar is '
        'open', (tester) async {
      final env = _Env();
      env.clock.time = DateTime.utc(2026, 12, 20, 21, 59); // Sunday, 23:59.
      await _pump(tester, env);
      expect(find.text('Sunday, December 20'), findsOneWidget);

      await passTo(tester, env, DateTime.utc(2026, 12, 20, 21, 59, 59));
      expect(find.text('Sunday, December 20'), findsOneWidget);
      await passTo(tester, env, DateTime.utc(2026, 12, 20, 22));
      expect(find.text('Monday, December 21'), findsOneWidget);
      expect(find.text('Dec 21 – Dec 27, 2026 · this week'), findsOneWidget);

      await _tap(tester, find.byTooltip('Add class'));
      expect(find.textContaining('Repeats every Monday'), findsOneWidget);
    });

    testWidgets('is there when the student comes back to the app', (
      tester,
    ) async {
      final env = _Env();
      await _pump(tester, env);
      expect(find.text('Monday, December 14'), findsOneWidget);
      // The phone slept, so no timer ran.
      env.clock.time = DateTime.utc(2026, 12, 15, 8);
      _leaveAndComeBack(tester);
      await tester.pumpAndSettle();
      expect(find.text('Tuesday, December 15'), findsOneWidget);
    });

    testWidgets('keeps the day the student picked', (tester) async {
      final env = _Env();
      env.clock.time = DateTime.utc(2026, 12, 14, 21, 59);
      await _pump(tester, env);
      await _tap(tester, find.byKey(const Key('calendarDay-2026-12-17')));
      await passTo(tester, env, DateTime.utc(2026, 12, 14, 22));
      expect(find.text('Thursday, December 17'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('calendarToday')));
      expect(find.text('Tuesday, December 15'), findsOneWidget);
    });

    // 10:30 UTC is the 13th in the first zone and the 15th in the second, so
    // whatever zone this computer has, one of them is on another date.
    for (final (zone, today, midnight) in [
      (
        'Pacific/Pago_Pago',
        LocalDate(2026, 12, 13),
        DateTime.utc(2026, 12, 14, 11),
      ),
      (
        'Pacific/Kiritimati',
        LocalDate(2026, 12, 15),
        DateTime.utc(2026, 12, 15, 10),
      ),
    ]) {
      testWidgets('date changes start today in $zone, not in the zone of the '
          'phone', (tester) async {
        AvailabilityOverride notAvailable(LocalDate date) =>
            AvailabilityOverride(
              localDate: date,
              availableSlots: const [],
              updatedAt: updatedAt,
            );
        final env = _Env(
          timeZone: zone,
          overrides: [
            notAvailable(today.addDays(-1)),
            notAvailable(today),
            notAvailable(today.addDays(1)),
          ],
        );
        env.clock.time = DateTime.utc(2026, 12, 14, 10, 30);
        await _pump(tester, env);
        await _tap(tester, find.byTooltip('Study availability'));
        await _tap(tester, find.text('Date changes'));
        Finder card(LocalDate date) =>
            find.byKey(Key('override-${date.toIsoString()}'));
        expect(card(today.addDays(-1)), findsNothing);
        expect(card(today), findsOneWidget);
        expect(card(today.addDays(1)), findsOneWidget);

        // The next day, without a new start of the app.
        await passTo(tester, env, midnight);
        expect(card(today), findsNothing);
        expect(card(today.addDays(1)), findsOneWidget);
      });
    }
  });

  testWidgets('an unknown time zone in the profile shows a message, not a '
      'broken screen', (tester) async {
    final env = _Env(timeZone: 'Africa/Cairoo');
    await _pump(tester, env);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('unknown time zone'), findsOneWidget);

    // The other pages of the app bar still open.
    await _tap(tester, find.byTooltip('Study availability'));
    await _tap(tester, find.text('Date changes'));
    expect(find.text('No date changes'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Corrected in the profile: the calendar comes back by itself.
    await env.profiles.updateProfile(
      buildStudentProfile().copyWith(timeZone: 'Africa/Cairo'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Monday, December 14'), findsOneWidget);
  });

  testWidgets('a profile load error shows a safe message', (tester) async {
    final env = _Env();
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...env.overrides,
          studentProfileOf.overrideWith(
            (ref, _) => Stream<StudentProfile?>.error(StateError('offline')),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const CalendarScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load your profile time zone.'), findsOneWidget);
    expect(find.textContaining('offline'), findsNothing);
  });
}
