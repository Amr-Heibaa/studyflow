import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/notifications/data/reminder_scheduler.dart';
import 'package:studyflow/features/notifications/domain/reminders.dart';
import 'package:studyflow/models/models.dart';

import 'fake_local_notifications.dart';

final _now = DateTime.utc(2026, 12, 7, 8);

Reminder _reminder(
  String id, {
  Duration after = const Duration(hours: 1),
  String? title,
  bool weekly = false,
  String zone = 'Africa/Cairo',
}) => Reminder(
  type: weekly ? NotificationType.classReminder : NotificationType.deadline,
  sourceId: id,
  fireAt: _now.add(after),
  timeZoneId: zone,
  title: title ?? id,
  body: 'body',
  isWeekly: weekly,
);

ReminderPlan _plan(String uid, List<Reminder> reminders) =>
    ReminderPlan(uid: uid, reminders: reminders);

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  late FakeLocalNotifications phone;

  /// A new run of the app on the same phone.
  ReminderScheduler start([DateTime? now]) =>
      ReminderScheduler(phone, FixedClock(now ?? _now));
  setUp(() => phone = FakeLocalNotifications());

  test('sets each reminder once, however often the plan arrives', () async {
    final scheduler = start()..switchAccount('a');
    final plan = _plan('a', [_reminder('t1'), _reminder('c1', weekly: true)]);
    await scheduler.sync(plan);
    await scheduler.sync(plan);
    await scheduler.sync(plan);
    expect(phone.alarms, hasLength(2));
    expect(phone.log, ['schedule t1', 'schedule c1']);
    final byTitle = {for (final a in phone.alarms.values) a.title: a};
    expect(byTitle['t1']!.at, _now.add(const Duration(hours: 1)));
    expect(byTitle['t1']!.weekly, isFalse);
    expect(byTitle['c1']!.weekly, isTrue);
    expect(byTitle['c1']!.timeZoneId, 'Africa/Cairo');
  });

  test('never sets a reminder whose time has passed', () async {
    final scheduler = start()..switchAccount('a');
    await scheduler.sync(
      _plan('a', [
        _reminder('past', after: const Duration(minutes: -1)),
        _reminder('now', after: Duration.zero),
        _reminder('next', after: const Duration(minutes: 1)),
      ]),
    );
    expect(phone.titles, {'next'});
  });

  test('a changed time replaces the reminder under the same ID', () async {
    final scheduler = start()..switchAccount('a');
    await scheduler.sync(_plan('a', [_reminder('t1')]));
    final id = phone.alarms.keys.single;
    await scheduler.sync(
      _plan('a', [_reminder('t1', after: const Duration(hours: 5))]),
    );
    expect(phone.alarms.keys.single, id);
    expect(phone.alarms[id]!.at, _now.add(const Duration(hours: 5)));
  });

  test('a weekly reminder moves with the time zone', () async {
    final scheduler = start()..switchAccount('a');
    await scheduler.sync(_plan('a', [_reminder('c1', weekly: true)]));
    await scheduler.sync(
      _plan('a', [_reminder('c1', weekly: true, zone: 'Asia/Tokyo')]),
    );
    expect(phone.alarms.values.single.timeZoneId, 'Asia/Tokyo');
  });

  test('removes a reminder that is not wanted any more', () async {
    final scheduler = start()..switchAccount('a');
    await scheduler.sync(_plan('a', [_reminder('t1'), _reminder('t2')]));
    await scheduler.sync(_plan('a', [_reminder('t2')]));
    expect(phone.titles, {'t2'});
    await scheduler.sync(_plan('a', []));
    expect(phone.titles, isEmpty);
  });

  test('a time moved into the past removes the reminder', () async {
    final scheduler = start()..switchAccount('a');
    await scheduler.sync(_plan('a', [_reminder('t1')]));
    await scheduler.sync(
      _plan('a', [_reminder('t1', after: const Duration(hours: -1))]),
    );
    expect(phone.alarms, isEmpty);
  });

  test('a due reminder that Android has not delivered yet stays', () async {
    final plan = _plan('a', [_reminder('t1')]);
    final first = start()..switchAccount('a');
    await first.sync(plan);
    final later = start(_now.add(const Duration(hours: 1, minutes: 5)))
      ..switchAccount('a');
    await later.sync(plan);
    expect(phone.alarms, hasLength(1));
  });

  test('a due weekly reminder is not moved to next week too early', () async {
    ReminderPlan next(Duration after) =>
        _plan('a', [_reminder('c1', weekly: true, after: after)]);
    final first = start()..switchAccount('a');
    await first.sync(next(const Duration(hours: 1)));
    final due = phone.alarms.values.single.at;

    // Android is 5 minutes late when the student opens the app.
    final open = start(due.add(const Duration(minutes: 5)))..switchAccount('a');
    await open.sync(next(const Duration(days: 7, hours: 1)));
    expect(phone.alarms.values.single.at, due);

    final later = start(due.add(const Duration(hours: 2)))..switchAccount('a');
    await later.sync(next(const Duration(days: 7, hours: 1)));
    expect(phone.alarms.values.single.at, due.add(const Duration(days: 7)));
  });

  test('a shown reminder stays while it is right, then goes', () async {
    final scheduler = start()..switchAccount('a');
    final plan = _plan('a', [_reminder('t1')]);
    await scheduler.sync(plan);
    phone.deliver(phone.alarms.keys.single);
    final later = start(_now.add(const Duration(hours: 2)))..switchAccount('a');
    await later.sync(plan);
    expect(phone.visible, hasLength(1));
    // The task is completed.
    await later.sync(_plan('a', []));
    expect(phone.visible, isEmpty);
  });

  test(
    'a start of the app sets the reminders again, without doubles',
    () async {
      final plan = _plan('a', [_reminder('t1'), _reminder('t2')]);
      final first = start()..switchAccount('a');
      await first.sync(plan);
      phone.log.clear();
      final second = start()..switchAccount('a');
      await second.sync(plan);
      expect(phone.log, ['schedule t1', 'schedule t2']);
      expect(phone.alarms, hasLength(2));
    },
  );

  test('one refused reminder does not stop the plan and is retried', () async {
    final scheduler = start()..switchAccount('a');
    phone.scheduleError = StateError('too many alarms');
    await scheduler.sync(_plan('a', [_reminder('t1')]));
    expect(phone.alarms, isEmpty);
    phone.scheduleError = null;
    await scheduler.sync(_plan('a', [_reminder('t1')]));
    expect(phone.titles, {'t1'});
  });

  test('sets at most the soonest $maxScheduledReminders', () async {
    final scheduler = start()..switchAccount('a');
    await scheduler.sync(
      _plan('a', [
        _reminder('past', after: const Duration(hours: -1)),
        for (var i = 1; i <= maxScheduledReminders + 5; i++)
          _reminder('t$i', after: Duration(hours: i)),
      ]),
    );
    expect(phone.alarms, hasLength(maxScheduledReminders));
    expect(phone.titles, contains('t$maxScheduledReminders'));
    expect(phone.titles, isNot(contains('t${maxScheduledReminders + 1}')));
  });

  test('sooner reminders replace the latest ones above the limit', () async {
    final scheduler = start()..switchAccount('a');
    final far = [
      for (var i = 1; i <= maxScheduledReminders; i++)
        _reminder('far$i', after: Duration(days: 30, hours: i)),
    ];
    await scheduler.sync(_plan('a', far));
    await scheduler.sync(
      _plan('a', [
        for (var i = 1; i <= 5; i++)
          _reminder('near$i', after: Duration(hours: i)),
        ...far,
      ]),
    );
    expect(phone.alarms, hasLength(maxScheduledReminders));
    expect(phone.titles, containsAll(['near1', 'near5', 'far1']));
    expect(phone.titles, isNot(contains('far$maxScheduledReminders')));
  });

  group('accounts', () {
    test('logout removes scheduled and shown reminders', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(_plan('a', [_reminder('t1'), _reminder('t2')]));
      phone.deliver(phone.alarms.keys.first);
      await scheduler.switchAccount(null);
      expect(phone.titles, isEmpty);
    });

    test('A to B directly clears A before B is set', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(_plan('a', [_reminder('secret A')]));
      phone.deliver(phone.alarms.keys.single);
      phone.log.clear();
      scheduler.switchAccount('b');
      await scheduler.sync(_plan('b', [_reminder('of B')]));
      expect(phone.log, ['cancelAll', 'schedule of B']);
      expect(phone.titles, {'of B'});
    });

    test('a late plan of A is ignored after the switch', () async {
      final scheduler = start()..switchAccount('a');
      scheduler.switchAccount(null);
      await scheduler.sync(_plan('a', [_reminder('secret A')]));
      scheduler.switchAccount('b');
      await scheduler.sync(_plan('a', [_reminder('secret A')]));
      expect(phone.titles, isEmpty);
    });

    test('a logout while reminders are being set leaves none', () async {
      final scheduler = start()..switchAccount('a');
      phone.gate = Completer();
      final sync = scheduler.sync(
        _plan('a', [_reminder('t1'), _reminder('t2'), _reminder('t3')]),
      );
      await pumpEventQueue(); // t1 is on its way to Android.
      final logout = scheduler.switchAccount(null);
      phone.gate!.complete();
      await sync;
      await logout;
      // t1 arrived and was removed; the others were never set.
      expect(phone.log, ['schedule t1', 'cancelAll']);
      expect(phone.titles, isEmpty);
    });

    test('a logout and login of B while A is being set keeps only B', () async {
      final scheduler = start()..switchAccount('a');
      phone.gate = Completer();
      scheduler.sync(_plan('a', [_reminder('secret A'), _reminder('A2')]));
      await pumpEventQueue();
      scheduler
        ..switchAccount(null)
        ..switchAccount('b');
      final sync = scheduler.sync(_plan('b', [_reminder('of B')]));
      phone.gate!.complete();
      await sync;
      expect(phone.titles, {'of B'});
    });

    test('a reminder that fires during the logout is removed too', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(_plan('a', [_reminder('c1', weekly: true)]));
      phone.inFlight = phone.alarms.values.single;
      await scheduler.switchAccount(null);
      expect(phone.titles, isEmpty);
    });

    test('a resume while signed out removes what came later', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(_plan('a', [_reminder('c1', weekly: true)]));
      final late = phone.alarms.values.single;
      await scheduler.switchAccount(null);
      phone.visible[1] = phone.alarms[1] = late;
      await scheduler.switchAccount(null);
      expect(phone.titles, isEmpty);
    });

    test('one delivered after the clean-up is removed again', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(_plan('a', [_reminder('c1', weekly: true)]));
      final late = phone.alarms.values.single;
      void arrive() => phone.visible[1] = phone.alarms[1] = late;

      await scheduler.switchAccount(null);
      arrive();
      await scheduler.cleanUpAgain();
      expect(phone.titles, isEmpty, reason: 'signed out');

      await scheduler.switchAccount('b');
      arrive();
      await scheduler.cleanUpAgain();
      expect(phone.titles, isEmpty, reason: 'the data of B is loading');

      await scheduler.sync(_plan('b', [_reminder('of B')]));
      arrive();
      phone.log.clear();
      await scheduler.cleanUpAgain();
      expect(phone.titles, {'of B'});
      expect(phone.log, isNot(contains('schedule of B')));
    });

    test('a second clean-up at app start keeps the student\'s own', () async {
      final first = start()..switchAccount('a');
      await first.sync(_plan('a', [_reminder('t1')]));
      final second = start()..switchAccount('a');
      await second.cleanUpAgain();
      expect(phone.titles, {'t1'});
    });

    test('a failed clean-up is repeated before B gets a reminder', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(_plan('a', [_reminder('secret A')]));
      phone.cancelAllError = StateError('busy');
      await scheduler.switchAccount(null);
      await scheduler.switchAccount('b');
      await scheduler.sync(_plan('b', [_reminder('of B')]));
      expect(phone.titles, {'secret A'}, reason: 'nothing of B next to A');
      phone.cancelAllError = null;
      await scheduler.sync(_plan('b', [_reminder('of B')]));
      expect(phone.titles, {'of B'});
    });

    test('a failed clean-up is repeated on resume while signed out', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(_plan('a', [_reminder('secret A')]));
      phone.cancelAllError = StateError('busy');
      await scheduler.switchAccount(null);
      phone.cancelAllError = null;
      await scheduler.switchAccount(null);
      expect(phone.titles, isEmpty);
    });

    test('an app start while signed out clears leftovers', () async {
      final first = start()..switchAccount('a');
      await first.sync(_plan('a', [_reminder('secret A')]));
      await start().switchAccount(null);
      expect(phone.titles, isEmpty);
    });

    test('an app start as B removes what A left on the phone', () async {
      final first = start()..switchAccount('a');
      await first.sync(_plan('a', [_reminder('secret A'), _reminder('A2')]));
      phone.deliver(phone.alarms.keys.first);
      final second = start()..switchAccount('b');
      await second.sync(_plan('b', [_reminder('of B')]));
      expect(phone.titles, {'of B'});
    });
  });

  test('an app start as B clears A before the data of B is there', () async {
    final first = start()..switchAccount('a');
    await first.sync(_plan('a', [_reminder('secret A'), _reminder('A2')]));
    phone.deliver(phone.alarms.keys.first);
    await start().switchAccount('b');
    expect(phone.titles, isEmpty);
  });

  test('an app start of the same student keeps the reminders', () async {
    final first = start()..switchAccount('a');
    await first.sync(_plan('a', [_reminder('t1'), _reminder('t2')]));
    phone.log.clear();
    await start().switchAccount('a');
    expect(phone.titles, {'t1', 't2'});
    expect(phone.log, isEmpty);
  });

  // The app may be killed at any moment; Android still delivers and restores
  // what it holds, and the plugin may have lost its list (D-049).
  group('protection without the app', () {
    final change = Object();

    final planA = _plan('a', [_reminder('A1'), _reminder('A2', weekly: true)]);
    void deliverAll() => phone.alarms.keys.toList().forEach(phone.deliver);
    Set<String> visibleOwners() => {
      for (final alarm in phone.visible.values) alarm.owner,
    };

    test('a kill at any step of a logout shows nothing of A', () async {
      var killedSignedIn = 0;
      var killedSignedOut = 0;
      for (var calls = 0; ; calls++) {
        phone = FakeLocalNotifications();
        final scheduler = start()..switchAccount('a');
        await scheduler.sync(planA);
        deliverAll();

        // New reminders are being set when the student logs out.
        phone.callsUntilDeath = calls;
        scheduler
            .sync(
              _plan('a', [
                ...planA.reminders,
                _reminder('A3'),
                _reminder('A4'),
              ]),
            )
            .ignore();
        var signedOut = false;
        var finished = false;
        scheduler.beforeAccountChange(change).then((_) async {
          signedOut = true;
          await scheduler.switchAccount(null);
          finished = true;
        }).ignore();
        await pumpEventQueue();
        if (finished) break;
        signedOut ? killedSignedOut++ : killedSignedIn++;

        // The list was not saved either.
        phone
          ..callsUntilDeath = null
          ..untracked.addAll(phone.alarms.keys);
        if (signedOut) {
          expect(visibleOwners(), isEmpty, reason: 'shown, $calls calls');
          deliverAll();
          expect(visibleOwners(), isEmpty, reason: 'due, $calls calls');
        }

        // The next run of the app, first signed out, then with B.
        final next = start();
        await next.switchAccount(null);
        deliverAll();
        expect(visibleOwners(), isEmpty, reason: 'app start, $calls calls');
        next.switchAccount('b').ignore();
        await next.sync(_plan('b', [_reminder('of B')]));
        deliverAll();
        expect(visibleOwners(), {'b'}, reason: 'B, $calls calls');
      }
      expect(killedSignedIn, greaterThan(3));
      expect(killedSignedOut, greaterThan(1));
    });

    test('A gets the reminders back when the app was killed before the '
        'sign-out', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(planA);
      phone.callsUntilDeath = 1;
      scheduler.beforeAccountChange(change).ignore();
      await pumpEventQueue();
      expect(phone.allowedOwner, isNull);
      phone.callsUntilDeath = null;
      final next = start()..switchAccount('a');
      await next.sync(planA);
      deliverAll();
      expect(visibleOwners(), {'a'});
    });

    test('Android refuses A before the sign-out, without waiting for reminders '
        'that are being set', () async {
      final scheduler = start()..switchAccount('a');
      phone.gate = Completer();
      scheduler.sync(planA).ignore();
      await pumpEventQueue();
      var done = false;
      final logout = scheduler
          .beforeAccountChange(change)
          .then((_) => done = true);
      await pumpEventQueue();
      expect(phone.allowedOwner, isNull);
      expect(done, isFalse, reason: 'one is still on its way to Android');
      phone.gate!.complete();
      await logout;
      expect(phone.titles, isEmpty);
    });

    test('a plan that arrives during the logout sets nothing', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(planA);
      final logout = scheduler.beforeAccountChange(change);
      scheduler.sync(planA).ignore();
      await logout;
      await scheduler.sync(planA);
      await scheduler.cleanUpAgain();
      expect(phone.allowedOwner, isNull);
      expect(phone.titles, isEmpty);
    });

    test('a failed logout gives the student the reminders back', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(planA);
      phone.allowOnlyError = StateError('busy');
      await expectLater(
        scheduler.beforeAccountChange(change),
        throwsStateError,
      );
      phone.allowOnlyError = null;
      scheduler.accountChangeFailed(change);
      await scheduler.sync(planA);
      expect(phone.allowedOwner, 'a');
      expect(phone.titles, {'A1', 'A2'});
    });

    test('a sign-out that fails after the clean-up gives them back, without '
        'a new plan', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(planA);
      await scheduler.beforeAccountChange(change);
      expect(phone.titles, isEmpty);
      scheduler.accountChangeFailed(change);
      await pumpEventQueue();
      expect(phone.allowedOwner, 'a');
      expect(phone.titles, {'A1', 'A2'});

      // Never those of a student who has left.
      await scheduler.beforeAccountChange(change);
      await scheduler.switchAccount('b');
      scheduler.accountChangeFailed(change);
      await pumpEventQueue();
      expect(phone.allowedOwner, 'b');
      expect(phone.titles, isEmpty);
    });

    test('an older change that fails late does not undo a newer one', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(planA);
      final old = Object();
      await scheduler.beforeAccountChange(old);
      final logout = scheduler.beforeAccountChange(change);
      scheduler.accountChangeFailed(old);
      await logout;
      expect(phone.allowedOwner, isNull);
      // Also once the account has changed.
      await scheduler.switchAccount(null);
      await scheduler.switchAccount('b');
      scheduler.accountChangeFailed(change);
      await scheduler.beforeAccountChange(Object());
      scheduler.accountChangeFailed(change);
      await pumpEventQueue();
      expect(phone.allowedOwner, isNull);
    });

    test('a late answer to one attempt does not confirm the next', () async {
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(planA);
      final first = phone.allowOnlyGate = Completer();
      final failing = expectLater(
        scheduler.beforeAccountChange(change),
        throwsStateError,
        reason: 'A is allowed again',
      );
      await pumpEventQueue();
      phone.allowOnlyGate = null;
      scheduler.accountChangeFailed(change);
      first.complete();
      await failing;
      await pumpEventQueue();

      final second = phone.allowOnlyGate = Completer();
      var confirmed = false;
      final retry = scheduler
          .beforeAccountChange(Object())
          .then((_) => confirmed = true);
      await pumpEventQueue();
      expect(confirmed, isFalse);
      phone.allowOnlyGate = null;
      second.complete();
      await retry;
      expect(phone.allowedOwner, isNull);
    });

    for (final uid in [null, 'b']) {
      test('a session that ends without a logout (then: $uid)', () async {
        final scheduler = start()..switchAccount('a');
        await scheduler.sync(planA);
        phone.gate = Completer();
        scheduler.sync(_plan('a', [_reminder('A3')])).ignore();
        await pumpEventQueue();
        scheduler.switchAccount(uid).ignore();
        await pumpEventQueue();
        // The queue still waits.
        expect(phone.allowedOwner, uid);
        phone.gate!.complete();
        await scheduler.cleanUpAgain();
      });
    }

    test('a phone that cannot separate accounts gets no reminders', () async {
      phone.supportsOwners = false;
      final scheduler = start()..switchAccount('a');
      await scheduler.sync(planA);
      expect(phone.titles, isEmpty);
      expect(await scheduler.isSupported(), isFalse);
    });

    test('a failure of Android is not taken for an old phone', () async {
      final scheduler = start()..switchAccount('a');
      phone.allowOnlyError = StateError('busy');
      await scheduler.sync(planA);
      expect(phone.titles, isEmpty);
      expect(await scheduler.isSupported(), isTrue);
      phone.allowOnlyError = null;
      await scheduler.sync(planA);
      expect(phone.titles, {'A1', 'A2'});
    });
  });

  group('IDs', () {
    test('are stable, positive and different for each account', () {
      final reminders = [_reminder('t1'), _reminder('t1', weekly: true)];
      final a = reminderIds(_plan('uid-a', reminders));
      final b = reminderIds(_plan('uid-b', reminders));
      expect(a.keys, hasLength(2));
      expect(a.keys.toSet().intersection(b.keys.toSet()), isEmpty);
      expect(reminderIds(_plan('uid-a', reminders)).keys, a.keys);
      for (final id in [...a.keys, ...b.keys]) {
        expect(id, inInclusiveRange(0, 0x7fffffff));
      }
      // Written down, so an app update cannot change them unnoticed.
      expect(a.keys, [408485974, 1664386560]);
    });

    test('that would collide are made different', () {
      final ids = reminderIds(
        _plan('a', [_reminder('t1'), _reminder('t2'), _reminder('t3')]),
        hash: (_) => 0x7fffffff,
      );
      expect(ids.keys.toSet(), {0x7fffffff, 0, 1});
    });
  });
}
