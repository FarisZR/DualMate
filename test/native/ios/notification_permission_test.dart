import 'package:dualmate/common/ui/notification_api.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('a full week of previews leaves room for class alarms on iOS', () {
    expect(NotificationApi.iosPreviewSlots, DateTime.daysPerWeek);
    expect(NotificationApi.iosPreviewSlots + NotificationApi.iosClassSlots, 64);
  });

  test(
    'iOS only requests alerts on opt-in and does not require Android channels',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      IOSFlutterLocalNotificationsPlugin.registerWith();
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <String, dynamic>{};
      final cancelled = <int>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls[call.method] = call.arguments;
        if (call.method == 'cancel') {
          cancelled.add(call.arguments as int);
        }
        return switch (call.method) {
          'initialize' || 'requestPermissions' => true,
          'getActiveNotifications' => [
            {'id': 77},
            {'id': -99},
            {'id': NotificationApi.firstReservedNotificationId + 3},
          ],
          'checkPermissions' => {
            'isEnabled': calls.containsKey('requestPermissions'),
          },
          _ => null,
        };
      });
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(channel, null);
      });
      final api = NotificationApi();
      await api.initialize(requestRuntimePermission: false);
      expect(calls['initialize']['requestAlertPermission'], false);
      expect(calls['initialize']['requestSoundPermission'], false);
      expect(calls['initialize']['requestBadgePermission'], false);
      expect(calls.containsKey('requestPermissions'), false);
      expect(await api.areNotificationsEnabled(), false);
      expect(await api.requestRuntimePermission(), true);
      expect(await api.areNotificationsEnabled(), true);
      expect(await api.areClassRemindersEnabled(), true);
      expect(await api.canScheduleExactNotifications(), true);
      expect(calls['requestPermissions']['alert'], true);
      expect(calls['requestPermissions']['sound'], true);
      await api.cancelScheduleInformationNotifications();
      expect(cancelled, [77]);
    },
  );
}
