import 'package:dualmate/common/ui/notification_api.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls[call.method] = call.arguments;
        return switch (call.method) {
          'initialize' || 'requestPermissions' => true,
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
    },
  );
}
