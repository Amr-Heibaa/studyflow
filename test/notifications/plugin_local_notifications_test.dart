// SFP-33 (SF-029, D-049): what PluginLocalNotifications sends to the Android
// side of the plugin, and in which order. The channels behave as in Android.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';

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

  setUpAll(TimeZoneBootstrap.initialize);
  setUp(() {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    notifications = PluginLocalNotifications();
    channels = {'other'};
    scheduled = [];
    android7 = false;
    listIsOld = false;
    deleteIsIgnored = false;
    messenger.setMockMethodCallHandler(plugin, (call) async {
      switch (call.method) {
        case 'initialize':
          return true;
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
          channels.add((call.arguments as Map)['id'] as String);
        case 'deleteNotificationChannel':
          if (!deleteIsIgnored) channels.remove(call.arguments);
        case 'zonedSchedule':
          scheduled.add(call);
      }
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(plugin, null));

  Future<void> schedule(String owner) => notifications.schedule(
    owner: owner,
    id: 1,
    at: DateTime.now().add(const Duration(days: 1)),
    timeZoneId: 'Africa/Cairo',
    weekly: false,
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
    expect(await notifications.allowOnly('a'), isFalse);
  });
}
