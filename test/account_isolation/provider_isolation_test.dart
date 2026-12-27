// SFP-48: no provider exposes the previous student's data after sign-out or
// an account switch, whatever state the next student's reads are in.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart'
    show ProviderException, ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:studyflow/app/auth_gate.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/domain/calendar_events.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/calendar/providers/calendar_providers.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/courses/providers/course_details_provider.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/dashboard/domain/dashboard.dart';
import 'package:studyflow/features/dashboard/providers/dashboard_providers.dart';
import 'package:studyflow/features/notifications/domain/reminders.dart';
import 'package:studyflow/features/notifications/providers/notification_preferences_controller.dart';
import 'package:studyflow/features/notifications/providers/reminder_providers.dart';
import 'package:studyflow/features/onboarding/domain/setup_defaults.dart';
import 'package:studyflow/features/onboarding/providers/onboarding_providers.dart';
import 'package:studyflow/features/planner/domain/planner_input.dart';
import 'package:studyflow/features/planner/providers/planner_providers.dart';
import 'package:studyflow/features/planner/providers/planner_view_provider.dart';
import 'package:studyflow/features/planner/presentation/planner_availability_input.dart';
import 'package:studyflow/features/planner/presentation/planner_class_input.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/features/settings/providers/settings_providers.dart';
import 'package:studyflow/features/settings/providers/study_preferences_controller.dart';
import 'package:studyflow/features/settings/providers/theme_providers.dart';
import 'package:studyflow/features/study_tracking/providers/study_tracking_providers.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/features/scanner/providers/task_review_providers.dart';
import 'package:studyflow/features/tasks/domain/task_form_input.dart';
import 'package:studyflow/models/models.dart';

import 'package:studyflow/features/statistics/domain/study_statistics.dart';
import 'package:studyflow/features/statistics/providers/statistics_providers.dart';

import 'account_fixtures.dart';

/// A provider under test and how to tell whose value it holds.
typedef _Case = ({
  ProviderListenable<AsyncValue<Object?>> provider,
  String? Function(Object? value) owner,
});

String _byText(String text) => text.contains('A') ? 'A' : 'B';

final _direct = <String, _Case>{
  'studentProfileProvider': (
    provider: studentProfileProvider,
    owner: (v) => (v! as StudentProfile).uid == 'uid-a' ? 'A' : 'B',
  ),
  'userSettingsProvider': (
    provider: userSettingsProvider,
    owner: (v) => (v! as UserSettings).dailyLimitMinutes == 120 ? 'A' : 'B',
  ),
  'timetableClassesProvider': (
    provider: timetableClassesProvider,
    owner: (v) => _byText((v! as List<TimetableClass>).single.location!),
  ),
  'weeklyAvailabilityProvider': (
    provider: weeklyAvailabilityProvider,
    owner: (v) =>
        (v! as StudyAvailability).slotsFor(DateTime.monday).isEmpty ? 'B' : 'A',
  ),
  'upcomingOverridesProvider': (
    provider: upcomingOverridesProvider,
    owner: _overrideOwner,
  ),
  'plannerHorizonOverridesProvider': (
    provider: plannerHorizonOverridesProvider,
    owner: _overrideOwner,
  ),
  'calendarOverridesProvider': (
    provider: calendarOverridesProvider(isolationWeek),
    owner: _overrideOwner,
  ),
  'coursesProvider': (provider: coursesProvider, owner: _courseOwner),
  'taskCoursesProvider': (provider: taskCoursesProvider, owner: _courseOwner),
  'archivedCoursesProvider': (
    provider: archivedCoursesProvider,
    owner: _courseOwner,
  ),
  'tasksProvider': (provider: tasksProvider, owner: _taskOwner),
  'studySessionsProvider': (
    provider: studySessionsProvider(sessionWindowFor(isolationWeek)),
    owner: _sessionOwner,
  ),
  'calendarSessionsProvider': (
    provider: calendarSessionsProvider(sessionWindowFor(isolationWeek)),
    owner: _sessionOwner,
  ),
  'studyLogsProvider': (
    provider: studyLogsProvider,
    owner: (v) =>
        (v! as List<StudyLog>).single.taskId.endsWith('A') ? 'A' : 'B',
  ),
  'plannerStateProvider': (
    provider: plannerStateProvider,
    owner: (v) => (v! as PlannerState).inputRevision == 1 ? 'A' : 'B',
  ),
};

final _derived = <String, _Case>{
  'studyStatisticsProvider (today)': (
    provider: studyStatisticsProvider((
      period: StatisticsPeriod.today,
      courseId: null,
    )),
    owner: (v) => (v! as StudyStatistics).studiedMinutes == 30 ? 'A' : 'B',
  ),
  'dashboardHeaderProvider': (
    provider: dashboardHeaderProvider,
    owner: (v) => (v! as DashboardHeader).firstName == 'Amina' ? 'A' : 'B',
  ),
  'dashboardClassesProvider': (
    provider: dashboardClassesProvider,
    owner: (v) {
      final item = (v! as DashboardClasses).today.single;
      return {
        item.course.name[0],
        item.timetableClass.id.split('-').last,
      }.join('+');
    },
  ),
  'dashboardDeadlinesProvider': (
    provider: dashboardDeadlinesProvider,
    owner: (v) {
      final d = v! as DashboardDeadlines;
      final item = [...d.overdue, ...d.upcoming].single;
      return {item.course.name[0], item.task.id.split('-').last}.join('+');
    },
  ),
  'dashboardPlanProvider': (
    provider: dashboardPlanProvider,
    owner: (v) {
      final next = (v! as DashboardPlan).next!;
      return {
        next.session.id.split('-').last,
        next.task.id.split('-').last,
        next.course.name[0],
      }.join('+');
    },
  ),
  'dashboardSetupProvider': (
    provider: dashboardSetupProvider,
    owner: (v) => (v! as DashboardSetup).hasStudyTime ? 'A' : 'B',
  ),
  'studyStatisticsProvider': (
    provider: studyStatisticsProvider((
      period: StatisticsPeriod.last7Days,
      courseId: null,
    )),
    owner: (v) => (v! as StudyStatistics).studiedMinutes == 30 ? 'A' : 'B',
  ),
  'visibleClassesProvider': (
    provider: visibleClassesProvider,
    owner: (v) => _byText((v! as List<TimetableClass>).single.location!),
  ),
  'plannerClassSlotsProvider': (
    provider: plannerClassSlotsProvider,
    owner: (v) => _byText((v! as List<ClassSlot>).single.id.split('-').last),
  ),
  'filteredTasksProvider': (provider: filteredTasksProvider, owner: _taskOwner),
  'calendarTimeZoneProvider': (
    provider: calendarTimeZoneProvider,
    owner: (v) => v == 'Africa/Nairobi' ? 'A' : 'B',
  ),
  'calendarWeekProvider': (
    provider: calendarWeekProvider(isolationWeek),
    // A's class is on Monday, B's on Tuesday.
    owner: (v) => (v! as List<CalendarDay>).first.events.isNotEmpty ? 'A' : 'B',
  ),
  'plannerViewProvider': (
    provider: plannerViewProvider,
    owner: (v) => (v! as PlannerView).dailyLimitMinutes == 120 ? 'A' : 'B',
  ),
  'invalidSessionsProvider': (
    provider: invalidSessionsProvider,
    // Both sessions are outside their student's study time.
    owner: (v) => (v! as Map<String, String>).keys.single.split('-').last,
  ),
  'courseDetailsProvider': (
    provider: courseDetailsProvider('course-1'),
    // Course, task and study time (A 30 minutes, B 45) of one student.
    owner: (v) {
      final d = v! as CourseDetails;
      return {
        d.course.name[0],
        d.tasks.single.id.split('-').last,
        switch (d.progress.studiedMinutes) {
          30 => 'A',
          45 => 'B',
          _ => '?',
        },
      }.join('+');
    },
  ),
  'reminderPlanProvider': (
    provider: reminderPlanProvider,
    owner: (v) {
      final plan = v! as ReminderPlan;
      final tag = _byText(
        plan.reminders.firstWhere((r) => r.isWeekly).body.split(' ').last,
      );
      expect(plan.uid, 'uid-${tag.toLowerCase()}', reason: 'data and account');
      return tag;
    },
  ),
  'planningSetupProvider': (
    provider: planningSetupProvider,
    owner: (v) => (v! as PlanningSetupStatus).canGeneratePlan ? 'A' : 'B',
  ),
  'plannerAvailabilityInputProvider': (
    provider: plannerAvailabilityInputProvider,
    owner: (v) =>
        (v! as PlannerAvailabilityInput).prefs.dailyLimitMinutes == 120
        ? 'A'
        : 'B',
  ),
};

String? _sessionOwner(Object? v) {
  final sessions = v! as List<StudySession>;
  return sessions.isEmpty ? null : sessions.single.id.split('-').last;
}

String _overrideOwner(Object? v) =>
    (v! as List<AvailabilityOverride>).single.availableSlots!.isEmpty
    ? 'B'
    : 'A';
String _courseOwner(Object? v) =>
    (v! as List<Course>).single.name.startsWith('A') ? 'A' : 'B';
String _taskOwner(Object? v) =>
    (v! as List<AcademicTask>).single.id.endsWith('A') ? 'A' : 'B';

ProviderContainer _container(TwoAccounts accounts) {
  final container = ProviderContainer(
    overrides: [
      ...accounts.overrides,
      statisticsClockProvider.overrideWithValue(FixedClock(isolationNow)),
    ],
    // Two fast automatic retries, then a final error.
    retry: (count, error) =>
        error is Exception && error is! ProviderException && count < 2
        ? const Duration(milliseconds: 1)
        : null,
  );
  addTearDown(container.dispose);
  // AuthGate always listens to the signed-in account; without a listener
  // Riverpod pauses the auth stream and a sign-out would go unnoticed.
  container.listen(currentUidProvider, (_, _) {});
  return container;
}

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await pumpEventQueue();
  }
}

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  for (final MapEntry(key: name, value: target) in {
    ..._direct,
    ..._derived,
  }.entries) {
    group(name, () {
      late TwoAccounts accounts;
      late ProviderContainer container;

      /// Every value the provider ever exposes, in order, as its owner.
      late List<String> seen;

      String? holds() {
        final value = container.read(target.provider);
        return value.hasValue ? target.owner(value.value) : null;
      }

      Future<void> start({required bool listened}) async {
        accounts = TwoAccounts(signedIn: accountA);
        if (name == 'dashboardClassesProvider') {
          // Both have a class today, so today's list names its owner.
          accounts.a.classDay = accounts.b.classDay = isolationNow.weekday;
        }
        container = _container(accounts);
        seen = [];
        if (listened) {
          container.listen(target.provider, (_, next) {
            if (next.hasValue) {
              final owner = target.owner(next.value);
              if (owner != null) seen.add(owner);
            }
          });
        } else {
          // Keep it alive only while A is signed in, then let go.
          final sub = container.listen(target.provider, (_, _) {});
          await _settle();
          expect(holds(), 'A', reason: 'A loads first');
          sub.close();
          return;
        }
        await _settle();
        expect(holds(), 'A', reason: 'A loads first');
      }

      test('sign-out clears it', () async {
        await start(listened: true);
        await accounts.signOut();
        await _settle();
        expect(holds(), isNull);
      });

      test('sign-out clears it when nothing listens', () async {
        await start(listened: false);
        await accounts.signOut();
        await _settle();
        expect(holds(), isNull);
      });

      for (final viaSignOut in [true, false]) {
        final path = viaSignOut ? 'A, sign-out, B' : 'A directly to B';

        test('$path: loading, failing, retried and late answers', () async {
          await start(listened: true);
          accounts.b.mode = ReadMode.waiting;
          seen.clear();
          if (viaSignOut) {
            await accounts.signOut();
            await _settle();
          }
          await accounts.signIn(accounts.b);
          await _settle();
          expect(holds(), isNull, reason: 'B is loading');

          accounts.a.deliver();
          await _settle();
          expect(holds(), isNull, reason: 'A answered late');

          accounts.b.deliver();
          await _settle();
          // The statistics session read starts after its profile resolves.
          if (name.startsWith('studyStatisticsProvider')) {
            accounts.b.deliver();
            await _settle();
          }
          expect(holds(), 'B', reason: 'B loaded');
          expect(seen, everyElement('B'), reason: 'no A value was notified');
        });

        test('$path: a failed read exposes no value', () async {
          await start(listened: true);
          accounts.b.mode = ReadMode.failing;
          if (viaSignOut) {
            await accounts.signOut();
            await _settle();
          }
          await accounts.signIn(accounts.b);
          await _settle();
          expect(container.read(target.provider).hasError, isTrue);
          expect(holds(), isNull);

          accounts.b.deliver();
          await _settle();
          // The statistics session read starts after its profile resolves.
          if (name.startsWith('studyStatisticsProvider')) {
            accounts.b.deliver();
            await _settle();
          }
          expect(holds(), 'B', reason: 'B recovered');
        });
      }

      test('A, B, A restores A', () async {
        await start(listened: true);
        for (final next in [accounts.b, accounts.a]) {
          await accounts.signOut();
          await _settle();
          await accounts.signIn(next);
          await _settle();
          expect(holds(), next.tag);
        }
      });
    });
  }

  test(
    'retry planner state and sessions only connects the current account',
    () async {
      final accounts = TwoAccounts(signedIn: accountA);
      final container = _container(accounts);
      final sessions = studySessionsProvider(sessionWindowFor(isolationWeek));
      container.listen(sessions, (_, _) {});
      container.listen(plannerStateProvider, (_, _) {});
      await _settle();
      accounts.b.mode = ReadMode.failing;
      await accounts.signIn(accounts.b);
      await _settle();
      expect(accounts.a.openReads, 0);
      expect(container.read(sessions).hasError, isTrue);
      expect(container.read(plannerStateProvider).hasError, isTrue);
      accounts.b.mode = ReadMode.data;
      container.invalidate(studySessionsOf);
      container.invalidate(plannerStateOf);
      await _settle();
      expect(_sessionOwner(container.read(sessions).requireValue), 'B');
      expect(
        container.read(plannerStateProvider).requireValue.inputRevision,
        2,
      );
      expect(accounts.a.openReads, 0);
    },
  );

  test('refreshing within one account keeps its value visible', () async {
    final accounts = TwoAccounts(signedIn: accountA);
    final container = _container(accounts);
    container.listen(studentProfileProvider, (_, _) {});
    await _settle();
    accounts.a.mode = ReadMode.waiting;
    container.invalidate(studentProfileOf);
    await _settle();
    final profile = container.read(studentProfileProvider);
    expect(profile.isLoading, isTrue);
    expect(profile.value?.fullName, 'Amina Alpha');
  });

  test(
    'combined data is loading, not failed, while a read is retried',
    () async {
      final accounts = TwoAccounts(signedIn: accountA);
      accounts.a.mode = ReadMode.failing;
      final container = ProviderContainer(
        overrides: [
          ...accounts.overrides,
          statisticsClockProvider.overrideWithValue(FixedClock(isolationNow)),
        ],
        retry: (_, _) => const Duration(minutes: 1),
      );
      addTearDown(container.dispose);
      container.listen(planningSetupProvider, (_, _) {});
      await _settle();
      expect(container.read(planningSetupProvider).hasError, isFalse);
      expect(container.read(planningSetupProvider).isLoading, isTrue);
    },
  );

  test('sign-out closes the reads that only the auth gate uses', () async {
    final accounts = TwoAccounts(signedIn: accountA);
    final container = _container(accounts);
    container.listen(authStatusProvider, (_, _) {});
    await _settle();
    expect(
      accounts.a.openReads,
      1,
      reason: 'the profile, for first-time setup',
    );
    await accounts.signOut();
    await _settle();
    expect(accounts.a.openReads, 0);
  });

  test('a reminder change of A never reaches B', () async {
    final accounts = TwoAccounts(signedIn: accountA);
    final container = _container(accounts);
    container.listen(notificationPreferencesControllerProvider, (_, _) {});
    await _settle();
    final gate = accounts.a.writeGate = Completer<void>();
    final save = container
        .read(notificationPreferencesControllerProvider.notifier)
        .setEnabled(NotificationType.exam, enabled: false);
    await _settle();
    await accounts.signIn(accounts.b);
    await _settle();
    PreferencesEdit edit() =>
        container.read(notificationPreferencesControllerProvider);
    expect((edit().change, edit().saving), (null, false));
    gate.completeError(Exception('late'));
    expect(await save, isFalse);
    await _settle();
    expect(edit().failed, isFalse, reason: 'B did not save anything');
    expect(accounts.a.savedSettings, hasLength(1));
    expect(accounts.b.savedSettings, isEmpty);
  });

  // SFP-27: A stores Dark, B stores Light.
  group('theme', () {
    late TwoAccounts accounts;
    late ProviderContainer container;

    /// Every mode the app applies, in order.
    late List<ThemeMode> applied;
    ThemeMode mode() => container.read(themeModeProvider);
    Future<void> select(ThemePreference theme) =>
        container.read(themeControllerProvider.notifier).select(theme);

    setUp(() async {
      accounts = TwoAccounts(signedIn: accountA);
      accounts.a.theme = ThemePreference.dark;
      accounts.b.theme = ThemePreference.light;
      container = _container(accounts);
      applied = [];
      container.listen(themeModeProvider, (_, next) => applied.add(next));
      await _settle();
      expect(mode(), ThemeMode.dark);
      applied.clear();
    });

    for (final viaSignOut in [true, false]) {
      final path = viaSignOut ? 'A, sign-out, B' : 'A directly to B';
      for (final read in [ReadMode.waiting, ReadMode.failing]) {
        test('$path: System until B\'s ${read.name} read answers', () async {
          accounts.b.mode = read;
          if (viaSignOut) {
            await accounts.signOut();
            await _settle();
            expect(mode(), ThemeMode.system);
          }
          await accounts.signIn(accounts.b);
          await _settle();
          accounts.a.deliver();
          await _settle();
          expect(mode(), ThemeMode.system);
          accounts.b.deliver();
          await _settle();
          expect(applied, [ThemeMode.system, ThemeMode.light]);
        });
      }
    }

    test('A, B, A: each gets the stored theme back', () async {
      for (final (next, expected) in [
        (accounts.b, ThemeMode.light),
        (accounts.a, ThemeMode.dark),
      ]) {
        await accounts.signOut();
        await _settle();
        expect(mode(), ThemeMode.system);
        await accounts.signIn(next);
        await _settle();
        expect(mode(), expected);
      }
    });

    for (final fails in [false, true]) {
      test('a save of A that ${fails ? 'fails' : 'ends'} after the switch '
          'never changes B', () async {
        final gate = accounts.a.writeGate = Completer<void>();
        final saving = select(ThemePreference.system);
        // A second choice is waiting for the first save.
        await select(ThemePreference.dark);
        await accounts.signOut();
        await _settle();
        await accounts.signIn(accounts.b);
        await _settle();
        applied.clear();
        expect(container.read(themeControllerProvider), const ThemeChange());
        fails ? gate.completeError(Exception('late')) : gate.complete();
        await saving;
        await _settle();
        expect(applied, isEmpty);
        expect(container.read(themeControllerProvider), const ThemeChange());
        expect(accounts.a.writes, 1, reason: 'the waiting choice is dropped');
        expect(accounts.b.writes, 0);
      });
    }

    test('an old save of A does not disturb a new one after A, B, A', () async {
      final old = accounts.a.writeGate = Completer<void>();
      final first = select(ThemePreference.system);
      await accounts.signOut();
      await _settle();
      await accounts.signIn(accounts.b);
      await _settle();
      await accounts.signOut();
      await _settle();
      await accounts.signIn(accounts.a);
      await _settle();
      final current = accounts.a.writeGate = Completer<void>();
      final second = select(ThemePreference.light);
      old.completeError(Exception('late'));
      await first;
      expect(
        container.read(themeControllerProvider),
        const ThemeChange(choice: ThemePreference.light, saving: true),
      );
      current.complete();
      await second;
      await _settle();
      expect(mode(), ThemeMode.light);
      expect(accounts.b.writes, 0);
    });

    for (final next in ['signed out', 'B']) {
      test(
        'a save of A ending with the auth event ($next) is dropped quietly',
        () async {
          // Riverpod has heard of the switch but not rebuilt the controller.
          final gate = accounts.a.writeGate = Completer<void>();
          final saving = select(ThemePreference.system);
          container.listen(authStateProvider, (_, _) {
            if (!gate.isCompleted) gate.complete();
          });
          next == 'B'
              ? await accounts.signIn(accounts.b)
              : await accounts.signOut();
          await saving;
          await _settle();
          expect(accounts.a.writes, 1);
          expect(accounts.b.writes, 0);
          expect(container.read(themeControllerProvider), const ThemeChange());
        },
      );
    }
  });

  group('writes started by A', () {
    test('the last class conflict is forgotten', () async {
      final accounts = TwoAccounts(signedIn: accountA);
      final container = _container(accounts);
      container.listen(timetableControllerProvider, (_, _) {});
      container.listen(timetableClassesProvider, (_, _) {});
      await _settle();
      final controller = container.read(timetableControllerProvider.notifier);
      final result = await controller.save(
        accounts.a.timetableClass.copyWith(id: 'other'),
        isNew: true,
      );
      expect(result, ClassSaveResult.conflict);
      expect(controller.lastConflict, isNotNull);
      await accounts.signIn(accounts.b);
      await _settle();
      expect(
        container.read(timetableControllerProvider.notifier).lastConflict,
        isNull,
      );
    });

    test('a class save that finishes late never reaches B', () async {
      final accounts = TwoAccounts(signedIn: accountA);
      final container = _container(accounts);
      container.listen(timetableControllerProvider, (_, _) {});
      accounts.a.mode = ReadMode.waiting;
      container.listen(timetableClassesProvider, (_, _) {});
      await _settle();
      final save = container
          .read(timetableControllerProvider.notifier)
          .save(
            accounts.a.timetableClass.copyWith(dayOfWeek: DateTime.sunday),
            isNew: true,
          );
      await _settle();
      await accounts.signIn(accounts.b);
      await _settle();
      accounts.a.deliver();
      expect(await save, ClassSaveResult.failed);
      expect(accounts.b.addedClasses, isEmpty);
    });

    test('setup preferences that finish late never reach B', () async {
      final accounts = TwoAccounts(signedIn: accountA);
      final container = _container(accounts);
      container.listen(onboardingControllerProvider, (_, _) {});
      accounts.a.mode = ReadMode.waiting;
      container.listen(userSettingsProvider, (_, _) {});
      await _settle();
      final save = container
          .read(onboardingControllerProvider.notifier)
          .savePreferences(
            sessionMinutes: 30,
            breakMinutes: 5,
            dailyLimitMinutes: 60,
          );
      await _settle();
      await accounts.signIn(accounts.b);
      await _settle();
      accounts.a.deliver();
      expect(await save, isFalse);
      expect(accounts.b.savedSettings, isEmpty);
    });

    test('a profile save that finishes late never reaches B', () async {
      final accounts = TwoAccounts(signedIn: accountA);
      final container = _container(accounts);
      container.listen(profileControllerProvider, (_, _) {});
      accounts.a.mode = ReadMode.waiting;
      container.listen(studentProfileProvider, (_, _) {});
      await _settle();
      final save = container
          .read(profileControllerProvider.notifier)
          .save(
            fullName: 'Amina New',
            university: null,
            timeZone: 'Africa/Nairobi',
          );
      await _settle();
      await accounts.signIn(accounts.b);
      await _settle();
      accounts.a.deliver();
      expect(await save, isFalse);
      expect(accounts.b.savedProfiles, isEmpty);
    });
  });

  group('a write of A that ends after the switch leaves B\'s state alone', () {
    final writes =
        <
          String,
          (
            ProviderListenable<AsyncValue<void>>,
            Future<Object?> Function(ProviderContainer, AccountData),
          )
        >{
          'profile': (
            profileControllerProvider,
            (c, a) => c
                .read(profileControllerProvider.notifier)
                .save(fullName: 'New', university: null, timeZone: 'UTC'),
          ),
          'setup': (
            onboardingControllerProvider,
            (c, a) => c
                .read(onboardingControllerProvider.notifier)
                .savePreferences(
                  sessionMinutes: 30,
                  breakMinutes: 5,
                  dailyLimitMinutes: 60,
                ),
          ),
          'study preferences': (
            studyPreferencesControllerProvider,
            (c, a) => c
                .read(studyPreferencesControllerProvider.notifier)
                .save(dailyLimitMinutes: 60),
          ),
          'timetable': (
            timetableControllerProvider,
            (c, a) => c
                .read(timetableControllerProvider.notifier)
                .save(
                  a.timetableClass.copyWith(
                    id: 'new',
                    dayOfWeek: DateTime.sunday,
                  ),
                  isNew: true,
                ),
          ),
          'availability': (
            availabilityControllerProvider,
            (c, a) => c
                .read(availabilityControllerProvider.notifier)
                .saveWeekly(a.weekly),
          ),
          'course': (
            courseControllerProvider,
            (c, a) =>
                c.read(courseControllerProvider.notifier).archive('course-1'),
          ),
          'study log': (
            studyLogControllerProvider,
            (c, a) => c
                .read(studyLogControllerProvider.notifier)
                .record(
                  StudyLog(
                    id: 'log-A',
                    taskId: 'task-A',
                    courseId: 'course-1',
                    studiedAt: isolationNow,
                    actualMinutes: 30,
                    method: StudyLogMethod.manual,
                    createdAt: isolationNow,
                  ),
                ),
          ),
          'task': (
            taskControllerProvider,
            (c, a) =>
                c.read(taskControllerProvider.notifier).complete('task-A'),
          ),
          'scanned task': (
            taskReviewControllerProvider,
            (c, a) => c
                .read(taskReviewControllerProvider.notifier)
                .save(
                  TaskFormInput(
                    courseId: 'course-1',
                    title: 'Scanned by A',
                    description: '',
                    type: AcademicTaskType.quiz,
                    deadlineDate: DateTime(2027, 1, 14),
                    deadlineHour: 10,
                    deadlineMinute: 0,
                    timeZoneId: 'Africa/Nairobi',
                    priority: AcademicTaskPriority.medium,
                    estimatedMinutes: '60',
                    status: AcademicTaskStatus.pending,
                  ),
                ),
          ),
        };
    for (final MapEntry(key: name, value: (controller, write))
        in writes.entries) {
      test(name, () async {
        final accounts = TwoAccounts(signedIn: accountA);
        final container = _container(accounts);
        container.listen(controller, (_, _) {});
        await _settle();
        final gate = accounts.a.writeGate = Completer<void>();
        final pending = write(container, accounts.a);
        await _settle();
        expect(container.read(controller).isLoading, isTrue);
        await accounts.signIn(accounts.b);
        await _settle();
        expect(
          container.read(controller),
          const AsyncData<void>(null),
          reason: 'B starts idle',
        );
        gate.completeError(Exception('A failed late'));
        await pending;
        expect(container.read(controller).hasError, isFalse);
        expect(accounts.a.writes, 1);
        expect(accounts.b.writes, 0);
      });

      // B can only sign in on the login form, which exists once A's screens
      // are gone, so a late tap of A meets the signed-out state.
      test('$name, sent after the session ended, is written nowhere', () async {
        final accounts = TwoAccounts(signedIn: accountA);
        final container = _container(accounts);
        container.listen(controller, (_, _) {});
        await _settle();
        await accounts.signOut();
        await pumpEventQueue();
        final late = write(container, accounts.a);
        await _settle();
        await accounts.signIn(accounts.b);
        await _settle();
        await late;
        expect(accounts.a.writes, 0);
        expect(accounts.b.writes, 0);
        expect(container.read(controller), const AsyncData<void>(null));
      });
    }

    test('setup courses, switched between two of them', () async {
      final accounts = TwoAccounts(signedIn: accountA);
      final container = _container(accounts);
      container.listen(onboardingControllerProvider, (_, _) {});
      await _settle();
      final gate = accounts.a.writeGate = Completer<void>();
      final pending = container
          .read(onboardingControllerProvider.notifier)
          .addCourses([
            for (final id in ['one', 'two'])
              SetupCourseDraft(id: id, name: id, code: '', color: '#635BDB'),
          ], onSaved: (_) {});
      await _settle();
      expect(accounts.a.writes, 1);
      await accounts.signIn(accounts.b);
      await _settle();
      gate.complete();
      await pending;
      expect(accounts.b.writes, 0);
      expect(
        container.read(onboardingControllerProvider),
        const AsyncData<void>(null),
      );
    });

    for (final fails in [false, true]) {
      test('focus timer, ${fails ? 'failed' : 'saved'}', () async {
        final accounts = TwoAccounts(signedIn: accountA);
        var now = isolationNow;
        final container = ProviderContainer(
          overrides: [
            ...accounts.overrides,
            studyTrackingClockProvider.overrideWithValue(_Clock(() => now)),
          ],
        );
        addTearDown(container.dispose);
        final timer = focusTimerControllerProvider(
          const FocusTimerTarget(
            taskId: 'task-1',
            courseId: 'course-1',
            minutes: 25,
          ),
        );
        container.listen(timer, (_, _) {});
        await _settle();
        container.read(timer.notifier).start();
        now = now.add(const Duration(minutes: 10));
        final gate = accounts.a.writeGate = Completer<void>();
        final pending = container.read(timer.notifier).finish();
        await _settle();
        expect(container.read(timer).saving, isTrue);
        await accounts.signIn(accounts.b);
        await _settle();
        fails ? gate.completeError(Exception('late')) : gate.complete();
        expect(
          await pending,
          fails ? FocusFinishOutcome.failed : FocusFinishOutcome.recorded,
        );
        expect(accounts.a.writes, 1);
        expect(accounts.b.writes, 0);
        expect(container.read(timer).timer.isReady, isTrue);
        expect(container.read(timer).loggedMinutes, isNull);
      });
    }
  });
}

final class _Clock implements Clock {
  _Clock(this._now);
  final DateTime Function() _now;
  @override
  DateTime now() => _now();
}
