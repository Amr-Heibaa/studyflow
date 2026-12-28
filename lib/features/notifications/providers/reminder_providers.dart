import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell_destinations.dart';
import '../../../core/services/local_notifications.dart';
import '../../../core/utils/account_data.dart';
import '../../../core/utils/time_zone_converter.dart';
import '../../../models/calendar_enums.dart';
import '../../../models/local_date.dart';
import '../../auth/domain/account_guard.dart';
import '../../auth/providers/auth_providers.dart';
import '../../calendar/providers/availability_providers.dart';
import '../../calendar/providers/calendar_providers.dart';
import '../../calendar/providers/timetable_providers.dart';
import '../../courses/providers/course_providers.dart';
import '../../planner/providers/planner_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../../settings/providers/settings_providers.dart';
import '../../tasks/providers/task_providers.dart';
import '../data/reminder_scheduler.dart';
import '../domain/reminders.dart';

/// One scheduler for the whole app run: it outlives every account.
final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (ref) => ReminderScheduler(
    ref.watch(localNotificationsProvider),
    ref.watch(calendarClockProvider),
  ),
);

/// The signed-in student's reminders, from the same live data as the calendar.
/// Loading until all of it is there, so reminders are never removed because
/// something was not loaded yet.
final reminderPlanProvider = Provider.autoDispose<AsyncValue<ReminderPlan>>((
  ref,
) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return const AsyncLoading();
  // A new account has no planner state until its setup is done. Reading it
  // before that ends in an error that this provider would keep alive for Home
  // and the Planner too (SFP-38).
  // Only while it runs: after a failed setup (a start without a connection)
  // the stored data still sets the reminders.
  final setup = ref.watch(accountSetupProvider(uid));
  if (setup.isLoading && !setup.hasValue) return const AsyncLoading();
  final now = ref.watch(calendarClockProvider).now().toUtc();
  final zone = ref.watch(calendarTimeZoneProvider);
  final settings = ref.watch(userSettingsProvider);
  final courses = ref.watch(coursesProvider);
  final classes = ref.watch(timetableClassesProvider);
  final tasks = ref.watch(tasksProvider);
  // Not waited for: it gives nothing while a change made offline is not sent
  // yet. Without it an alert can only stay too long; nothing is removed.
  final lastAcceptedAt = ref.watch(plannerStateProvider).value?.lastAcceptedAt;
  // The planner's window, so both share one stream and know the same missed
  // sessions: two weeks back and the seven planned days.
  final today = LocalDate.fromDateTime(now);
  final sessions = ref.watch(
    studySessionsProvider((
      from: sessionWindowFor(today.addDays(-14)).from,
      to: sessionWindowFor(today).to,
    )),
  );
  try {
    return combineAccountData(
      [zone, settings, courses, classes, tasks, sessions],
      () => ReminderPlan(
        uid: uid,
        reminders: buildReminders(
          now: now,
          timeZoneId: zone.requireValue,
          preferences: settings.requireValue.notifications,
          courses: courses.requireValue,
          classes: classes.requireValue,
          tasks: tasks.requireValue,
          sessions: sessions.requireValue,
          lastAcceptedAt: lastAcceptedAt,
        ),
      ),
    );
  } on InvalidTimeZoneException catch (error, stack) {
    // The profile accepts any name of the right shape. Keep what is set.
    return AsyncError(error, stack);
  }
});

/// When the phone is cleaned a second time after an account change. An
/// assumption: Android gives no limit for a delivery that is under way.
const lateDeliveryCheck = Duration(seconds: 30);

/// Keeps the phone's reminders in step with the signed-in student.
/// `StudyFlowApp` watches it, so it runs as long as the app, also while signed
/// out.
final reminderSyncProvider = Provider<void>((ref) {
  final scheduler = ref.watch(reminderSchedulerProvider);
  final notifications = ref.watch(localNotificationsProvider);
  final guard = _ReminderGuard(
    scheduler,
    signedIn: () {
      final auth = ref.read(authStateProvider);
      return auth.hasError ? null : auth.value?.uid;
    },
    // The scheduler has set the last plan again. Some of its reminders may be
    // over, so make a new one too if the data is there.
    onFailed: () => ref.invalidate(reminderPlanProvider),
  );
  final guards = ref.watch(accountGuardsProvider)..add(guard);
  var asked = false;
  Timer? lateCheck;

  // A tapped reminder, until it is known who is signed in: a tap can start
  // the app.
  String? tapped;
  void openTapped() {
    if (!ref.mounted) return;
    final auth = ref.read(authStateProvider);
    final payload = tapped;
    if (payload == null || !auth.hasValue || auth.hasError) return;
    tapped = null;
    final uid = auth.value?.uid;
    if (uid == null) return;
    // Only the tab: closing the screens above it could lose the student's
    // input. The Planner proposes the new plan itself (SF-026).
    final tab = switch (reminderKeyOf(payload, uid: uid)?.split('/').first) {
      Reminder.overdueKey => ShellTab.tasks,
      final kind when kind == NotificationType.missedSession.name =>
        ShellTab.planner,
      _ => null,
    };
    if (tab != null) ref.read(shellTabProvider.notifier).select(tab);
  }

  notifications.listenToTaps((id, payload) {
    if (id != null) scheduler.removeTapped(id).ignore();
    tapped = payload;
    openTapped();
  }).ignore();

  // Listens to the sign-in itself: its listeners run at once, while a derived
  // provider would wait for the next frame.
  ref.listen(authStateProvider, fireImmediately: true, (before, auth) {
    // Not known (yet): keep what is scheduled.
    if (!auth.hasValue || auth.hasError) return;
    scheduler.switchAccount(auth.value?.uid);
    if (before?.value != null && before?.value?.uid != auth.value?.uid) {
      lateCheck?.cancel();
      lateCheck = Timer(lateDeliveryCheck, scheduler.cleanUpAgain);
    }
    // Not at once: the tab still has to follow the new account, to Home.
    scheduleMicrotask(openTapped);
  });
  ref.listen(reminderPlanProvider, fireImmediately: true, (_, plan) {
    // Loading or failed: keep what is scheduled.
    if (plan is! AsyncData<ReminderPlan>) return;
    scheduler.sync(plan.value);
    if (asked || plan.value.reminders.isEmpty) return;
    // Ask when there is something to remind of. Reminders are scheduled
    // either way, so they work if the student allows them later.
    asked = true;
    notifications.requestPermission().ignore();
  });

  final lifecycle = AppLifecycleListener(
    // The app may not run any more when [lateCheck] is due.
    onHide: scheduler.cleanUpAgain,
    onResume: () {
      final auth = ref.read(authStateProvider);
      if (auth.hasValue && !auth.hasError) {
        scheduler.switchAccount(auth.value?.uid);
      }
      if (ref.read(reminderPlanProvider).hasError) {
        // This provider keeps the reads alive, so a failed one would stay.
        ref
          ..invalidate(studentProfileOf)
          ..invalidate(userSettingsOf)
          ..invalidate(coursesOf)
          ..invalidate(timetableClassesOf)
          ..invalidate(tasksOf)
          ..invalidate(plannerStateOf)
          ..invalidate(studySessionsOf);
      }
      // Time has passed: a new day, and reminders that are over.
      ref.invalidate(reminderPlanProvider);
    },
  );
  ref
    ..onDispose(() => guards.remove(guard))
    ..onDispose(lifecycle.dispose)
    ..onDispose(() => lateCheck?.cancel());
});

class _ReminderGuard implements AccountGuard {
  _ReminderGuard(
    this._scheduler, {
    required this.signedIn,
    required this.onFailed,
  });

  final ReminderScheduler _scheduler;

  /// Who is signed in now; null if nobody is or if it is not certain.
  final String? Function() signedIn;
  final void Function() onFailed;

  @override
  Future<void> beforeAccountChange(Object change) =>
      _scheduler.beforeAccountChange(change);

  @override
  Future<void> accountChangeFailed(Object change) async {
    try {
      await _scheduler.accountChangeFailed(change, signedIn: signedIn());
    } finally {
      onFailed();
    }
  }
}

/// Whether this phone can have reminders at all. Not account data.
final remindersSupportedProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(reminderSchedulerProvider).isSupported(),
  retry: (_, _) => null,
);

/// Whether Android shows this app's notifications. Not account data.
final notificationsAllowedProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(localNotificationsProvider).areAllowed(),
  retry: (_, _) => null,
);
