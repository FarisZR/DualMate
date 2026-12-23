import 'dart:async';

import 'package:dualmate/common/util/http_cancellation.dart';
import 'package:dualmate/common/util/service_request_failed.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a server that never answers fails instead of loading forever', () {
    fakeAsync((async) {
      Object? error;
      withHttpCancellation(null, (_) => Completer<String>().future).catchError((
        Object e,
      ) {
        error = e;
        return '';
      });
      async.elapse(const Duration(seconds: 21));
      expect(error, isA<ServiceRequestFailed>());
    });
  });
}
