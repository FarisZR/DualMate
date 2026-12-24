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

  test('non-Android WidgetHelper skips channel calls', () async {
    final methods = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WidgetHelper.platform, (call) async {
          methods.add(call.method);
          return false;
        });

    final helper = WidgetHelper(isAndroid: false);
    await helper.requestWidgetRefresh();
    expect(methods, isEmpty);
  });
}
