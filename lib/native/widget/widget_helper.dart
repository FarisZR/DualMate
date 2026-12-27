import 'dart:io';

import 'package:dualmate/common/logging/crash_reporting.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class WidgetHelper {
  static const platform = MethodChannel('com.fariszr.dualmate/widget');

  final bool _isAndroid;

  WidgetHelper({bool? isAndroid})
    : _isAndroid = isAndroid ?? Platform.isAndroid;

  // WidgetKit consumes an atomic snapshot of the same filtered data as the app.
  Future<void> Function()? publishSnapshot;

  Future<void> requestWidgetRefresh() async {
    try {
      if (!_isAndroid) {
        await publishSnapshot?.call();
        return;
      }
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
}
