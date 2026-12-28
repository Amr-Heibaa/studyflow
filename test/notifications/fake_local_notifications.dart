import 'dart:async';

import 'package:studyflow/core/services/local_notifications.dart';

typedef FakeAlarm = ({
  String owner,
  DateTime at,
  bool weekly,
  String timeZoneId,
  String title,
  String body,
  String payload,
});

/// Notifications as Android keeps them: outside the app, so they survive a new
/// scheduler (app start) and a restart of the phone. So does [allowedOwner].
class FakeLocalNotifications implements LocalNotifications {
  final alarms = <int, FakeAlarm>{};
  final visible = <int, FakeAlarm>{};

  /// Every call that changed something, in order.
  final log = <String>[];
  bool allowed = true;

  /// Set by [allowOnly]: Android drops what is due for anyone else.
  String? allowedOwner;

  /// False as on Android 7, which shows every notification that is due.
  bool supportsOwners = true;
  Object? allowOnlyError;

  /// A phone with channels that does not create the owner's again.
  bool losesChannel = false;
  int allowOnlyCalls = 0;

  /// Holds each [allowOnly]: Android does not answer.
  Completer<void>? allowOnlyGate;

  /// Ends the app after this many more calls: the next one changes nothing
  /// and nothing after it runs. Null: the app keeps running.
  int? callsUntilDeath;

  /// Alarms the plugin's list has lost: [scheduled] and [cancelAll] miss them.
  final untracked = <int>{};

  Future<void>? get _death => switch (callsUntilDeath) {
    null => null,
    0 => Completer<void>().future,
    final calls => () {
      callsUntilDeath = calls - 1;
      return null;
    }(),
  };

  /// The answer of the student or of Android to a request.
  bool grants = true;
  int requests = 0;
  int settingsOpened = 0;

  void Function(int? id, String payload)? _onTap;

  /// The payload of the notification whose tap starts the app.
  String? launchPayload;

  /// Holds each [schedule] before it reaches Android.
  Completer<void>? gate;
  Object? scheduleError;
  Object? cancelAllError;

  /// [cancelAll] removes only the first alarm before [cancelAllError].
  bool cancelsPartly = false;

  /// Holds each [cancelAll] before it reaches Android.
  Completer<void>? cancelAllGate;

  /// Android keeps this one, whatever [cancelAll] answers.
  int? stuck;

  /// An alarm that Android sent just before [cancelAll] and delivers after it.
  FakeAlarm? inFlight;

  /// Titles of everything scheduled or shown.
  Set<String> get titles => {
    for (final alarm in [...alarms.values, ...visible.values]) alarm.title,
  };

  /// Android delivers the alarm [id].
  void deliver(int id) {
    if (!supportsOwners || alarms[id]!.owner == allowedOwner) {
      visible[id] = alarms[id]!;
    }
    if (!alarms[id]!.weekly) alarms.remove(id);
  }

  /// The student taps the shown notification [id]. It stays until the app
  /// removes it: see [PluginLocalNotifications.schedule].
  void tap(int id) => _onTap?.call(id, visible[id]!.payload);

  KnownNotification _known(int id, FakeAlarm alarm, {String? payload}) =>
      (id: id, title: alarm.title, body: alarm.body, payload: payload);

  @override
  Future<bool> areAllowed() async => allowed;

  @override
  Future<bool> requestPermission() async {
    requests++;
    return allowed = grants;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<void> listenToTaps(
    void Function(int? id, String payload) onTap,
  ) async {
    _onTap = onTap;
    final payload = launchPayload;
    if (payload == null) return;
    final id = visible.keys.where((id) => visible[id]!.payload == payload);
    onTap(id.firstOrNull, payload);
  }

  @override
  Future<bool> allowOnly(String? owner) async {
    allowOnlyCalls++;
    if (_death case final death?) await death;
    await allowOnlyGate?.future;
    if (allowOnlyError case final error?) throw error;
    if (!supportsOwners) return false;
    allowedOwner = losesChannel ? null : owner;
    visible.removeWhere((_, alarm) => alarm.owner != owner);
    if (losesChannel && owner != null) throw StateError('No channel.');
    return owner != null;
  }

  @override
  Future<List<KnownNotification>> scheduled() async {
    if (_death case final death?) await death;
    return [
      for (final MapEntry(key: id, value: alarm) in alarms.entries)
        if (!untracked.contains(id)) _known(id, alarm, payload: alarm.payload),
    ];
  }

  @override
  Future<List<KnownNotification>> shown() async {
    if (_death case final death?) await death;
    return [
      for (final MapEntry(key: id, value: alarm) in visible.entries)
        _known(id, alarm),
    ];
  }

  @override
  Future<void> schedule({
    required String owner,
    required int id,
    required DateTime at,
    required String timeZoneId,
    required bool weekly,
    required String title,
    required String body,
    required String payload,
  }) async {
    if (_death case final death?) await death;
    await gate?.future;
    if (scheduleError case final error?) throw error;
    log.add('schedule $title');
    untracked.remove(id);
    alarms[id] = (
      owner: owner,
      at: at,
      weekly: weekly,
      timeZoneId: timeZoneId,
      title: title,
      body: body,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    if (_death case final death?) await death;
    log.add('cancel $id');
    alarms.remove(id);
    visible.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    if (_death case final death?) await death;
    await cancelAllGate?.future;
    if (cancelAllError case final error?) {
      if (cancelsPartly && alarms.isNotEmpty) alarms.remove(alarms.keys.first);
      throw error;
    }
    log.add('cancelAll');
    alarms.removeWhere((id, _) => !untracked.contains(id) && id != stuck);
    visible.clear();
    if (inFlight case final alarm?) {
      inFlight = null;
      visible[1] = alarms[1] = alarm;
    }
  }
}
