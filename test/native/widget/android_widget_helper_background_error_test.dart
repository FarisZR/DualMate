import 'package:dualmate/native/widget/widget_helper.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WidgetHelper.platform, null);
  });

  test('requestWidgetRefresh sends one refresh command on Android', () async {
    final methods = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WidgetHelper.platform, (call) async {
          methods.add(call.method);
          return null;
        });

    await WidgetHelper(isAndroid: true).requestWidgetRefresh();
    expect(methods, ['requestWidgetRefresh']);
  });

  test('requestWidgetRefresh swallows MissingPluginException', () async {
    final helper = WidgetHelper(isAndroid: true);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WidgetHelper.platform, (MethodCall _) async {
          throw MissingPluginException('No handler in background isolate');
        });

    await helper.requestWidgetRefresh();
  });

  test('requestWidgetRefresh swallows PlatformException', () async {
    final helper = WidgetHelper(isAndroid: true);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WidgetHelper.platform, (MethodCall _) async {
          throw PlatformException(code: 'channel_error');
        });

    await helper.requestWidgetRefresh();
  });

  test(
    'canScheduleExactAlarms returns channel result and falls back to false on error',
    () async {
      final helper = WidgetHelper(isAndroid: true);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(WidgetHelper.platform, (call) async {
            expect(call.method, 'canScheduleExactAlarms');
            return true;
          });
      expect(await helper.canScheduleExactAlarms(), isTrue);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(WidgetHelper.platform, (call) async {
            throw PlatformException(code: 'unavailable');
          });
      expect(await helper.canScheduleExactAlarms(), isFalse);
    },
  );

  test(
    'requestExactAlarmPermission invokes channel and ignores PlatformException',
    () async {
      final methods = <String>[];
      final helper = WidgetHelper(isAndroid: true);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(WidgetHelper.platform, (call) async {
            methods.add(call.method);
            throw PlatformException(code: 'unavailable');
          });

      await helper.requestExactAlarmPermission();
      expect(methods, ['requestExactAlarmPermission']);
    },
  );

  test(
    'non-Android WidgetHelper skips channel calls and allows exact alarms',
    () async {
      final methods = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(WidgetHelper.platform, (call) async {
            methods.add(call.method);
            return false;
          });

      final helper = WidgetHelper(isAndroid: false);
      await helper.requestWidgetRefresh();
      expect(await helper.canScheduleExactAlarms(), isTrue);
      await helper.requestExactAlarmPermission();
      expect(methods, isEmpty);
    },
  );
}
