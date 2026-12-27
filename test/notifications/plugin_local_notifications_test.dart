// SFP-33 (SF-029, D-049): what PluginLocalNotifications sends to the Android
// side of the plugin, and in which order. The channels behave as in Android.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/notifications/data/reminder_scheduler.dart';
import 'package:studyflow/features/notifications/domain/reminders.dart';
import 'package:studyflow/models/models.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const plugin = MethodChannel('dexterous.com/flutter/local_notifications');

  late PluginLocalNotifications notifications;
  late Set<String> channels;
  late List<MethodCall> scheduled;
  late bool android7;
  late bool listIsOld;
  late bool deleteIsIgnored;
  late bool createIsIgnored;
  Map<String, Object?>? launch;

  setUpAll(TimeZoneBootstrap.initialize);
  setUp(() {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    notifications = PluginLocalNotifications();
    channels = {'other'};
    scheduled = [];
    android7 = false;
    listIsOld = false;
    deleteIsIgnored = false;
    createIsIgnored = false;
    launch = null;
    messenger.setMockMethodCallHandler(plugin, (call) async {
      switch (call.method) {
        case 'initialize':
          return true;
        case 'getNotificationAppLaunchDetails':
          return launch;
        case 'getNotificationChannels':
          return [
            if (!android7 && !listIsOld)
              for (final id in channels)
                {
                  'id': id,
                  'name': 'name',
                  'showBadge': true,
                  'importance': 4,
                  'bypassDnd': false,
                  'playSound': true,
                  'enableVibration': true,
                  'enableLights': false,
                  'ledColor': 0,
                  'audioAttributesUsage': 5,
                },
          ];
        case 'createNotificationChannel':
          if (!android7 && !createIsIgnored) {
            channels.add((call.arguments as Map)['id'] as String);
          }
        case 'deleteNotificationChannel':
          if (!deleteIsIgnored) channels.remove(call.arguments);
        case 'zonedSchedule':
          scheduled.add(call);
        case 'pendingNotificationRequests':
          return [for (final call in scheduled) call.arguments];
        case 'getActiveNotifications':
          return <Object>[];
        case 'cancelAll':
          scheduled.clear();
      }
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(plugin, null));

  Future<void> schedule(
    String owner, {
    bool weekly = false,
    String timeZoneId = 'Africa/Cairo',
  }) => notifications.schedule(
    owner: owner,
    id: 1,
    at: DateTime.now().add(const Duration(days: 1)),
    timeZoneId: timeZoneId,
    weekly: weekly,
    title: 'title',
    body: 'body',
    payload: '',
  );

  test('only the channel of the current owner exists', () async {
    expect(await notifications.allowOnly('a'), isTrue);
    expect(channels, {'other', 'reminders_a'});
    expect(await notifications.allowOnly('b'), isTrue);
    expect(channels, {'other', 'reminders_b'});
    expect(await notifications.allowOnly(null), isFalse);
    expect(channels, {'other'});
  });

  test('a due reminder never brings its channel back', () async {
    await notifications.allowOnly('a');
    await schedule('a');
    final android =
        (scheduled.single.arguments as Map)['platformSpecifics'] as Map;
    expect(android['channelId'], 'reminders_a');
    expect(
      android['channelAction'],
      AndroidNotificationChannelAction.update.index,
    );
  });

  test('Android removes none by itself after a tap, so a tap on a closed '
      'group of them removes none', () async {
    await notifications.allowOnly('a');
    for (final weekly in [false, true]) {
      scheduled.clear();
      await schedule('a', weekly: weekly);
      final details = (scheduled.single.arguments as Map)['platformSpecifics'];
      expect((details as Map)['autoCancel'], isFalse);
    }
  });

  test('a weekly reminder repeats in the zone of the student', () async {
    await notifications.allowOnly('a');
    for (final (zone, sent) in [
      ('Africa/Cairo', 'Africa/Cairo'),
      ('UTC', 'Etc/UTC'), // Its full name.
    ]) {
      scheduled.clear();
      await schedule('a', weekly: true, timeZoneId: zone);
      expect((scheduled.single.arguments as Map)['timeZoneName'], sent);
    }
  });

  group('a tap', () {
    Map<String, Object?> response(String? payload) => {
      'notificationId': 7,
      'actionId': null,
      'input': null,
      'payload': payload,
      'notificationResponseType':
          NotificationResponseType.selectedNotification.index,
    };
    Future<void> tap(String? payload) => messenger.handlePlatformMessage(
      plugin.name,
      plugin.codec.encodeMethodCall(
        MethodCall('didReceiveNotificationResponse', response(payload)),
      ),
      (_) {},
    );

    test('while the app runs is reported', () async {
      final taps = <(int?, String)>[];
      await notifications.listenToTaps(
        (id, payload) => taps.add((id, payload)),
      );
      expect(taps, isEmpty);
      await tap('one');
      await tap(null);
      await tap('two');
      expect(taps, [(7, 'one'), (7, 'two')]);
    });

    test('that started the app is reported', () async {
      final taps = <(int?, String)>[];
      launch = {
        'notificationLaunchedApp': true,
        'notificationResponse': response('first'),
      };
      await notifications.listenToTaps(
        (id, payload) => taps.add((id, payload)),
      );
      expect(taps, [(7, 'first')]);
    });

    test('on the app icon is none', () async {
      final taps = <String>[];
      launch = {'notificationLaunchedApp': false};
      await notifications.listenToTaps((_, payload) => taps.add(payload));
      expect(taps, isEmpty);
    });
  });

  test('scheduling for anyone but the current owner fails', () async {
    await expectLater(schedule('a'), throwsStateError);
    await notifications.allowOnly('a');
    final late = schedule('a');
    unawaited(notifications.allowOnly(null));
    await expectLater(late, throwsStateError);
    await expectLater(schedule('b'), throwsStateError);
    expect(scheduled, isEmpty);
  });

  test('a later call wins, wherever the earlier one is', () async {
    for (final (from, to) in [('a', null), ('a', 'b'), (null, 'b')]) {
      for (var steps = 0; steps < 40; steps++) {
        for (final before in [
          <String>{},
          {'reminders_a'},
          {'reminders_b'},
        ]) {
          channels = {...before};
          final first = notifications.allowOnly(from);
          for (var i = 0; i < steps; i++) {
            await Future<void>.microtask(() {});
          }
          await Future.wait([first, notifications.allowOnly(to)]);
          expect(channels, {
            if (to != null) 'reminders_$to',
          }, reason: '$from then $to after $steps steps, had $before');
        }
      }
    }
  });

  test(
    'the last owner is refused even if the list misses the channel',
    () async {
      await notifications.allowOnly('a');
      listIsOld = true;
      await notifications.allowOnly(null);
      expect(channels, {'other'});
    },
  );

  test('a channel that stays is an error, not a success', () async {
    await notifications.allowOnly('a');
    deleteIsIgnored = true;
    await expectLater(notifications.allowOnly(null), throwsStateError);
    // As after a new start of the app, which does not know the last owner.
    await expectLater(
      PluginLocalNotifications().allowOnly(null),
      throwsStateError,
    );
  });

  test('a call for the same owner again wins too', () async {
    for (final owner in ['a', null]) {
      final other = owner == null ? 'a' : null;
      for (var steps = 0; steps < 40; steps++) {
        channels = {};
        Future<void> wait() async {
          for (var i = 0; i < steps; i++) {
            await Future<void>.microtask(() {});
          }
        }

        // An earlier call may fail its check; the last one must not.
        final first = notifications.allowOnly(owner).catchError((_) => false);
        await wait();
        final second = notifications.allowOnly(other).catchError((_) => false);
        await wait();
        await notifications.allowOnly(owner);
        await Future.wait([first, second]);
        expect(channels, {
          if (owner != null) 'reminders_$owner',
        }, reason: '$owner, $steps steps');
      }
    }
  });

  test('Android 7 cannot keep reminders to one account', () async {
    android7 = true;
    for (final owner in ['a', null, 'a', 'b']) {
      expect(await notifications.allowOnly(owner), isFalse);
    }
  });

  test(
    'a channel that does not come back is an error, not Android 7',
    () async {
      channels = {};
      await notifications.allowOnly('a');
      await notifications.allowOnly(null);
      createIsIgnored = true;
      await expectLater(notifications.allowOnly('a'), throwsStateError);
      await expectLater(notifications.allowOnly('b'), throwsStateError);
      expect(channels, isEmpty);
      createIsIgnored = false;
      expect(await notifications.allowOnly('a'), isTrue);
      expect(channels, {'reminders_a'});
    },
  );

  test('a logout that fails while the channel does not come back: reported, '
      'and set once by the next try', () async {
    final now = DateTime.utc(2026, 12, 7, 8);
    final scheduler = ReminderScheduler(notifications, FixedClock(now));
    final plan = ReminderPlan(
      uid: 'a',
      reminders: [
        for (final id in ['1', '2'])
          Reminder(
            type: NotificationType.deadline,
            sourceId: id,
            fireAt: DateTime.now().toUtc().add(const Duration(days: 1)),
            timeZoneId: 'Africa/Cairo',
            title: id,
            body: 'body',
          ),
      ],
    );
    scheduler.switchAccount('a').ignore();
    await scheduler.sync(plan);
    expect(scheduled, hasLength(2));

    for (var attempt = 0; attempt < 2; attempt++) {
      final change = Object();
      await scheduler.beforeAccountChange(change);
      expect(scheduled, isEmpty);
      createIsIgnored = true;
      await expectLater(
        scheduler.accountChangeFailed(change, signedIn: 'a'),
        throwsStateError,
      );
      expect(await scheduler.isSupported(), isTrue);
      expect(scheduled, isEmpty);
    }

    createIsIgnored = false;
    await scheduler.cleanUpAgain();
    await scheduler.cleanUpAgain();
    expect(channels, {'other', 'reminders_a'});
    expect(scheduled, hasLength(2));
  });
}
