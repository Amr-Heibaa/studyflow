import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../utils/time_zone_converter.dart';

/// The phone's notifications. Tests override it with a fake.
final localNotificationsProvider = Provider<LocalNotifications>(
  (ref) => PluginLocalNotifications(),
);

/// A scheduled or shown notification. Android does not tell the [payload] of
/// a shown one.
typedef KnownNotification = ({
  int id,
  String? title,
  String? body,
  String? payload,
});

/// Notifications on this phone (SF-029, D-049). They live outside the app: a
/// scheduled one is delivered while the app is closed and set again after a
/// restart, whoever is signed in. So every one has an owner, and Android shows
/// only those of the owner in [allowOnly]. Features use `ReminderScheduler` and
/// never this directly.
abstract interface class LocalNotifications {
  /// Whether Android shows this app's notifications.
  Future<bool> areAllowed();

  /// Asks the student on Android 13 and later. After two refusals Android
  /// answers false without asking.
  Future<bool> requestPermission();

  /// Opens this app's page in the notification settings of the phone.
  Future<void> openSettings();

  /// Calls [onTap] with the ID and payload of every notification the student
  /// taps, also of the one that started the app. It stays until [cancel]. A
  /// later call replaces [onTap].
  Future<void> listenToTaps(void Function(int? id, String payload) onTap);

  /// Lets Android show notifications of [owner] only, or of nobody (null), and
  /// removes the shown ones of others. Once this has completed it holds
  /// without the app, also for a notification that this app has lost track of,
  /// and after a restart. A later call wins over one that is still running.
  ///
  /// True if those of [owner] can be shown. False for nobody, and on Android 7,
  /// which cannot do this: schedule nothing there. Fails if it is not certain
  /// that everyone else is refused, or if a phone that can do this does not let
  /// [owner] have theirs.
  Future<bool> allowOnly(String? owner);

  Future<List<KnownNotification>> scheduled();
  Future<List<KnownNotification>> shown();

  /// Replaces the notification with the same [id]. Fails unless [owner] is the
  /// one in [allowOnly]. Android may deliver it late, without a guaranteed
  /// maximum: this app does not ask for exact alarms (D-049). [weekly] repeats
  /// at the same weekday and local time in [timeZoneId].
  Future<void> schedule({
    required String owner,
    required int id,
    required DateTime at,
    required String timeZoneId,
    required bool weekly,
    required String title,
    required String body,
    required String payload,
  });

  /// Removes the notification whether it is scheduled or shown.
  Future<void> cancel(int id);

  /// Removes every scheduled and shown notification.
  Future<void> cancelAll();
}

/// [LocalNotifications] on Android with `flutter_local_notifications`.
///
/// Each owner has their own notification channel, and only the current one's
/// exists. Android keeps the channels itself and drops a notification whose
/// channel is gone. Android 7 has no channels.
final class PluginLocalNotifications implements LocalNotifications {
  static const _channelPrefix = 'reminders';
  static const _channelName = 'Study reminders';
  static const _channelDescription =
      'Deadlines, exams, classes and study sessions';

  static String _channelOf(String owner) => '${_channelPrefix}_$owner';

  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;
  void Function(int? id, String payload)? _onTap;

  /// Set at once by [allowOnly]. Compared right before each call that adds
  /// something: calls reach Android in order, so a removal that follows wins.
  String? _owner;

  /// Android has listed a channel, which Android 7 never does.
  bool _hasChannels = false;

  /// The initialized plugin; a failed start is tried again on the next call.
  Future<FlutterLocalNotificationsPlugin> _open() async {
    try {
      await (_ready ??= _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
        ),
        onDidReceiveNotificationResponse: _tapped,
      ));
    } catch (_) {
      _ready = null;
      rethrow;
    }
    return _plugin;
  }

  void _tapped(NotificationResponse? response) {
    if (response?.payload case final payload?) {
      _onTap?.call(response!.id, payload);
    }
  }

  Future<AndroidFlutterLocalNotificationsPlugin?> _android() async =>
      (await _open())
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

  @override
  Future<bool> areAllowed() async =>
      await (await _android())?.areNotificationsEnabled() ?? false;

  @override
  Future<bool> requestPermission() async =>
      await (await _android())?.requestNotificationsPermission() ?? false;

  @override
  Future<void> openSettings() async =>
      (await _open()).openAppNotificationSettings();

  @override
  Future<void> listenToTaps(
    void Function(int? id, String payload) onTap,
  ) async {
    _onTap = onTap;
    final launch = await (await _open()).getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _tapped(launch?.notificationResponse);
    }
  }

  @override
  Future<bool> allowOnly(String? owner) async {
    final before = _owner;
    _owner = owner;
    // Does not need a started plugin, which could fail.
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;
    // At once and without asking Android what exists.
    if (before != null && before != owner) {
      await android.deleteNotificationChannel(channelId: _channelOf(before));
    }
    Future<Set<String>> channels() async {
      final all = await android.getNotificationChannels() ?? const [];
      if (all.isNotEmpty) _hasChannels = true;
      return {
        for (final channel in all)
          if (channel.id.startsWith(_channelPrefix)) channel.id,
      };
    }

    // Read again after each step: a later call may have changed the owner.
    bool isForeign(String id) => switch (_owner) {
      null => true,
      final current => id != _channelOf(current),
    };

    final foreign = (await channels()).where(isForeign).toList();
    for (final id in foreign) {
      if (isForeign(id)) await android.deleteNotificationChannel(channelId: id);
    }
    if (before != null || foreign.isNotEmpty) {
      final left = await channels();
      // A later call checks for itself.
      if (owner == _owner && left.any(isForeign)) {
        throw StateError('A channel of another account is left.');
      }
    }
    if (owner == null || owner != _owner) return false;
    final own = _channelOf(owner);
    // Also if it exists: that keeps the student's settings for it.
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        own,
        _channelName,
        description: _channelDescription,
        importance: Importance.high,
      ),
    );
    final exists = (await channels()).contains(own);
    // A later call checks for itself.
    if (!exists && _hasChannels && owner == _owner) {
      throw StateError('The channel of this account is missing.');
    }
    return exists;
  }

  @override
  Future<List<KnownNotification>> scheduled() async => [
    for (final n in await (await _open()).pendingNotificationRequests())
      (id: n.id, title: n.title, body: n.body, payload: n.payload),
  ];

  @override
  Future<List<KnownNotification>> shown() async => [
    for (final n in await (await _open()).getActiveNotifications())
      if (n.id case final id?
          when n.channelId?.startsWith(_channelPrefix) ?? false)
        (id: id, title: n.title, body: n.body, payload: n.payload),
  ];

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
    final plugin = await _open();
    if (owner != _owner) throw StateError('Not the current owner.');
    await plugin.zonedSchedule(
      id: id,
      // Only a weekly one needs the student's zone. The plugin sends a local
      // time, which can be ambiguous, or wrong with old zone data on the phone.
      scheduledDate: tz.TZDateTime.from(
        at,
        weekly ? TimeZoneConverter.locationOf(timeZoneId) : tz.UTC,
      ),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channelOf(owner),
          _channelName,
          channelDescription: _channelDescription,
          // The default creates a missing channel when the notification is
          // due, and would show it after a logout. This never creates one.
          channelAction: AndroidNotificationChannelAction.update,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          // Android groups two or more, and a tap on the closed group would
          // remove them all unread if it could remove each of them by itself.
          // The app removes the tapped one instead: see [listenToTaps].
          autoCancel: false,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
      payload: payload,
      matchDateTimeComponents: weekly
          ? DateTimeComponents.dayOfWeekAndTime
          : null,
    );
  }

  @override
  Future<void> cancel(int id) async => (await _open()).cancel(id: id);

  @override
  Future<void> cancelAll() async => (await _open()).cancelAll();
}
