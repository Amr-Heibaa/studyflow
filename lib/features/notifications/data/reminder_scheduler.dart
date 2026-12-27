import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/services/local_notifications.dart';
import '../../../core/utils/clock.dart';
import '../domain/reminders.dart';

/// Android phones can refuse an app's alarms above about 500.
const maxScheduledReminders = 300;

/// How long a due weekly reminder is left to Android, which may still deliver
/// it. An assumption from what was observed, not a guaranteed maximum.
const _deliveryWindow = Duration(hours: 1);

/// How long a logout waits for the clean-up alone, and after a failed logout
/// for the reminders to be back. The step before the clean-up, Android refusing
/// the account, has no limit of its own: `accountGuardLimit` covers both.
const reminderCleanUpLimit = Duration(seconds: 3);

const _clearPause = Duration(milliseconds: 100);

/// Makes the phone's notifications match one student's [ReminderPlan]
/// (SF-029, D-049).
///
/// Android delivers and restores reminders without the app, so the protection
/// of an account must not depend on the app still running:
/// * [beforeAccountChange] stops Android from showing anyone's reminders and
///   removes those of the signed-in student. Only then a sign-out begins. Both
///   are needed: after a power loss Android can have forgotten the first
///   (SFP-57). See [LocalNotifications.allowOnly].
///
/// Everything else keeps the phone tidy, so nothing of another account is left:
/// * [switchAccount] makes all earlier work stale at once, and removes every
///   scheduled and shown reminder before the next account's first one.
/// * Work runs one step at a time. A reminder that was being set during a
///   logout is therefore removed by the clean-up that follows it.
/// * [cleanUpAgain] removes one that Android delivers after the clean-up.
/// * IDs and payloads contain the account, so [sync] removes whatever another
///   account left on the phone before it adds a reminder.
class ReminderScheduler {
  ReminderScheduler(this._notifications, this._clock);

  final LocalNotifications _notifications;
  final Clock _clock;

  String? _uid;
  bool _accountKnown = false;

  /// The latest [beforeAccountChange], until the account has changed or it
  /// failed. Meanwhile nobody's reminders may appear.
  Object? _change;

  /// Whose reminders Android may show.
  String? get _owner => _change == null ? _uid : null;

  /// Whether Android can keep the current account's reminders to itself.
  bool _supported = true;

  /// Raised by every account switch and plan; older work stops.
  int _turn = 0;

  /// The current account is not the first one of this run of the app.
  bool _switched = false;

  /// The latest plan of the current account.
  ReminderPlan? _plan;

  /// The work for [_plan].
  Future<void> _applied = Future.value();

  /// Everything on the phone has to be removed before anything is added.
  bool _mustClear = false;

  /// Whether this run of the app has checked whose reminders the phone has.
  bool _ownerChecked = false;

  /// Payload and text of what this run of the app has set. The first [sync]
  /// after a start sets everything again: Android drops the alarms of an app
  /// that was force-stopped, but still lists them.
  final _set = <int, _Content>{};

  /// Shown reminders that the student tapped, until they are removed.
  final _tapped = <int>{};

  Future<void> _queue = Future.value();

  /// Call with every change of the signed-in student; null when signed out.
  Future<void> switchAccount(String? uid) {
    // Signed out: also when called again, in case one arrived since.
    if (uid == null) _mustClear = true;
    if (_accountKnown && uid == _uid) {
      return _mustClear ? _enqueue(_prepare) : _queue;
    }
    // At app start the same student's reminders stay: see [_prepare].
    if (_accountKnown) _mustClear = _switched = true;
    _accountKnown = true;
    _uid = uid;
    _plan = null;
    _change = null;
    _turn++;
    // A session that ended without a logout (revoked or disabled) had no
    // [beforeAccountChange]. Do not wait for earlier work; [_prepare] tries
    // again if this fails, and nobody signs in before it has worked.
    _notifications.allowOnly(_owner).ignore();
    return _enqueue(_prepare);
  }

  /// Completes when Android refuses everyone's reminders and those of the
  /// signed-in student are removed, so it is safe to sign out or in. An error,
  /// or a removal that takes longer than [reminderCleanUpLimit], means that it
  /// may not.
  Future<void> beforeAccountChange(Object change) async {
    _change = change;
    _turn++;
    await _notifications.allowOnly(null);
    // Undone or overtaken meanwhile, so nothing is confirmed.
    if (_owner != null) throw StateError('Reminders are allowed again.');
    if (_uid == null) return;
    // In the queue, so one that ends too late still ends before whatever
    // follows it: a new attempt, or the reminders that are set again.
    await _step(() async {
      if (_owner == null) await _clear();
    }).timeout(reminderCleanUpLimit);
    if (_owner != null) throw StateError('Reminders are allowed again.');
  }

  /// The account stays as it was. Its last plan is set again at once: a new
  /// one may not come while the student's data is loading or unavailable.
  /// An error means that reminders may be missing; the next [sync] or
  /// [cleanUpAgain] tries again.
  ///
  /// [signedIn] is the student who is signed in now. If that is not the one of
  /// the plan, or not certain, nobody gets reminders until [switchAccount].
  Future<void> accountChangeFailed(
    Object change, {
    required String? signedIn,
  }) async {
    if (!identical(change, _change)) return;
    _change = null;
    if (signedIn != _uid) {
      _accountKnown = false;
      _uid = _plan = null;
      _mustClear = true;
      _turn++;
      _notifications.allowOnly(null).ignore();
      _enqueue(_prepare).ignore();
      throw StateError('Not certain who is signed in.');
    }
    final allowed = _notifications.allowOnly(_owner);
    if (_uid == null) return allowed.ignore();
    if (_plan case final plan?) {
      allowed.ignore();
      _sync(plan).ignore();
      await _planIsSet().timeout(reminderCleanUpLimit);
    } else {
      await allowed.timeout(reminderCleanUpLimit);
    }
  }

  /// False on a phone that cannot keep reminders to one account (Android 7):
  /// it gets none.
  Future<bool> isSupported() async {
    await _queue;
    return _supported;
  }

  /// Sets, changes and removes reminders until the phone has exactly [plan].
  /// A plan of anyone but the current student is ignored.
  Future<void> sync(ReminderPlan plan) {
    if (_uid == null || plan.uid != _uid) return _queue;
    _sync(plan).ignore();
    return _queue;
  }

  Future<void> _sync(ReminderPlan plan) {
    _plan = plan;
    final turn = ++_turn;
    return _applied = _step(() => _apply(plan, () => turn == _turn));
  }

  /// Completes when the latest plan is set, also if it arrives meanwhile: the
  /// one before it then stops halfway, which is neither success nor failure.
  Future<void> _planIsSet() async {
    while (true) {
      final applied = _applied;
      try {
        await applied;
      } catch (_) {
        if (identical(applied, _applied)) rethrow;
      }
      if (identical(applied, _applied)) return;
    }
  }

  /// Removes what does not belong to the current account. Call some time after
  /// an account change: Android may have sent an alarm before the clean-up and
  /// deliver it afterwards, which shows it and sets a weekly one again.
  Future<void> cleanUpAgain() {
    if (_plan case final plan?) return sync(plan);
    // Nothing was set for this account yet, so whatever is there is not its
    // own. At app start it can be: that is left to [sync].
    if (_uid != null && !_switched) return _queue;
    _mustClear = true;
    return _enqueue(_prepare);
  }

  /// Removes the shown reminder [id] after the student tapped it: with the
  /// latest plan, or the first one if the tap started the app. The plan is
  /// needed because the removal also drops an alarm with the same [id].
  Future<void> removeTapped(int id) {
    _tapped.add(id);
    final plan = _plan;
    return plan == null ? _queue : sync(plan);
  }

  Future<void> _enqueue(Future<void> Function() work) {
    _step(work).ignore();
    return _queue;
  }

  /// Runs [work] after all earlier work and reports its error. The queue goes
  /// on after one.
  Future<void> _step(Future<void> Function() work) {
    final done = _queue.then((_) => work());
    _queue = done.catchError((Object error) {
      // The next plan, resume or start tries again. No student data here.
      debugPrint('StudyFlow: reminders not updated (${error.runtimeType}).');
    });
    return done;
  }

  /// Limits the phone to the current account and removes what another one left.
  /// True if reminders can be added.
  Future<bool> _prepare() async {
    final owner = _owner;
    var allowed = false;
    try {
      allowed = await _notifications.allowOnly(owner);
      if (owner != null && owner == _owner) _supported = allowed;
    } finally {
      // Also when that failed.
      await _clearIfNeeded();
    }
    return allowed;
  }

  Future<void> _clearIfNeeded() async {
    if (!_mustClear && !_ownerChecked) {
      // An earlier run may have ended before it removed another account's.
      // This cannot wait for [sync], which needs the student's data.
      final scheduled = await _notifications.scheduled();
      if (scheduled.any((known) => _uidOf(known.payload) != _uid)) {
        _mustClear = true;
      }
    }
    _ownerChecked = true;
    if (_mustClear) await _clear();
  }

  /// Removes everything and checks that nothing is left.
  Future<void> _clear() async {
    _set.clear();
    _tapped.clear();
    for (var tries = 1; ; tries++) {
      await _notifications.cancelAll();
      // One that Android was just delivering appears after the clean-up, and a
      // weekly one is set again.
      if ((await _notifications.scheduled()).isEmpty &&
          (await _notifications.shown()).isEmpty) {
        break;
      }
      if (tries == 5) throw StateError('Reminders are left.');
      // Android removes shown ones a moment after it has answered.
      if (tries > 1) await Future<void>.delayed(_clearPause);
    }
    _mustClear = false;
  }

  Future<void> _apply(ReminderPlan plan, bool Function() isCurrent) async {
    if (!await _prepare() || !isCurrent()) return;

    final now = _clock.now();
    var ahead = 0;
    final wanted = {
      for (final MapEntry(key: id, value: reminder) in reminderIds(
        plan,
      ).entries)
        // One that is due may be shown and stay; of the others the soonest.
        if (!reminder.fireAt.isAfter(now) || ahead++ < maxScheduledReminders)
          id: (reminder: reminder, content: _contentOf(plan.uid, reminder)),
    };
    // A plan from before a class reminder was due does not have its next time.
    // The app makes a new plan when the student is back in it.
    bool isTapped(int id) {
      final reminder = wanted[id]?.reminder;
      return _tapped.contains(id) &&
          (reminder == null ||
              !reminder.isWeekly ||
              reminder.fireAt.isAfter(now));
    }

    final scheduled = await _notifications.scheduled();
    final kept = {for (final known in scheduled) known.id};
    for (final known in [...scheduled, ...await _notifications.shown()]) {
      if (!isCurrent()) return;
      final content = wanted[known.id]?.content;
      if (content == null ||
          isTapped(known.id) ||
          known.title != content.title ||
          known.body != content.body ||
          (known.payload != null && known.payload != content.payload)) {
        _set.remove(known.id);
        kept.remove(known.id);
        await _notifications.cancel(known.id);
      }
    }
    if (!isCurrent()) return;
    _tapped.removeWhere(isTapped);

    var refused = 0;
    for (final MapEntry(key: id, value: (:reminder, :content))
        in wanted.entries) {
      if (!isCurrent()) return;
      if (_set[id] == content || !reminder.fireAt.isAfter(now)) continue;
      // This week's may still be on its way: setting it again would drop it.
      if (reminder.isWeekly &&
          kept.contains(id) &&
          reminder.fireAt
              .subtract(const Duration(days: 7))
              .add(_deliveryWindow)
              .isAfter(now)) {
        continue;
      }
      try {
        await _notifications.schedule(
          owner: plan.uid,
          id: id,
          at: reminder.fireAt,
          timeZoneId: reminder.timeZoneId,
          weekly: reminder.isWeekly,
          title: content.title,
          body: content.body,
          payload: content.payload,
        );
        _set[id] = content;
      } catch (error) {
        // One refused reminder does not stop the others.
        debugPrint('StudyFlow: a reminder was not set (${error.runtimeType}).');
        refused++;
      }
    }
    if (refused > 0) throw StateError('$refused reminders are missing.');
  }
}

typedef _Content = ({String title, String body, String payload});

_Content _contentOf(String uid, Reminder reminder) => (
  title: reminder.title,
  body: reminder.body,
  payload: jsonEncode({
    'uid': uid,
    'key': reminder.key,
    'at': reminder.schedule,
  }),
);

/// The account in a payload of [_contentOf]; null for anything else.
String? _uidOf(String? payload) => _read(payload, 'uid');

/// The [Reminder.key] in the payload of a notification of [uid]; null for
/// anything else.
String? reminderKeyOf(String payload, {required String uid}) =>
    _uidOf(payload) == uid ? _read(payload, 'key') : null;

String? _read(String? payload, String field) {
  try {
    return (jsonDecode(payload ?? '') as Map)[field] as String?;
  } catch (_) {
    return null;
  }
}

/// A stable Android ID (31 bits) for every reminder of [plan], in its order.
/// Two that would share an ID get neighbouring ones.
@visibleForTesting
Map<int, Reminder> reminderIds(
  ReminderPlan plan, {
  int Function(String text) hash = _hash,
}) {
  final idOf = <String, int>{};
  final used = <int>{};
  for (final key in plan.reminders.map((r) => r.key).toList()..sort()) {
    var id = hash('${plan.uid}/$key');
    while (!used.add(id)) {
      id = (id + 1) & 0x7fffffff;
    }
    idOf[key] = id;
  }
  return {for (final r in plan.reminders) idOf[r.key]!: r};
}

/// FNV-1a: `String.hashCode` may differ between runs of the app.
int _hash(String text) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(text)) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}
