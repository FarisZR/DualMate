import 'dart:io';

import 'package:dualmate/common/logging/crash_reporting.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class WidgetHelper {
  static const platform = MethodChannel('com.fariszr.dualmate/widget');

  final bool _isAndroid;

  WidgetHelper({bool? isAndroid})
    : _isAndroid = isAndroid ?? Platform.isAndroid;

  Future<void> requestWidgetRefresh() async {
    if (!_isAndroid) return;
    try {
      await platform.invokeMethod('requestWidgetRefresh');
    } on Exception catch (exception, trace) {
      if (kDebugMode) {
        debugPrint(
          'WidgetHelper.requestWidgetRefresh failed: $exception\n$trace',
        );
      }
      await reportException(exception, trace);
    }
  }

  Future<bool> canScheduleExactAlarms() async {
    if (!_isAndroid) return true;
    try {
      return await platform.invokeMethod<bool>('canScheduleExactAlarms') ??
          false;
    } on Exception catch (_) {
      return false;
    }
  }

  Future<void> requestExactAlarmPermission() async {
    if (!_isAndroid) return;
    try {
      await platform.invokeMethod('requestExactAlarmPermission');
    } on PlatformException catch (_) {}
  }
}
