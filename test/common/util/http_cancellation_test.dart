import 'dart:async';

import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/http_cancellation.dart';
import 'package:dualmate/common/util/service_request_failed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http_client_helper/http_client_helper.dart' as http;

/// A request to a server that accepts the connection and never answers.
Future<String> _silentServer(http.CancellationToken token) =>
    http.CancellationTokenSource.register(token, Completer<String>().future);

void main() {
  test('a server that never answers fails instead of loading forever', () {
    return expectLater(
      withHttpCancellation(
        null,
        _silentServer,
        timeout: const Duration(milliseconds: 20),
      ),
      throwsA(isA<ServiceRequestFailed>()),
    );
  });

  test('cancelling stays a cancellation and never becomes a failure', () async {
    final token = CancellationToken();
    final request = withHttpCancellation(token, _silentServer);
    final expectation = expectLater(
      request,
      throwsA(isA<OperationCancelledException>()),
    );
    token.cancel();
    await expectation;
  });

  test('an answer in time is returned', () async {
    expect(
      await withHttpCancellation(
        CancellationToken(),
        (_) async => 'ok',
        timeout: const Duration(milliseconds: 20),
      ),
      'ok',
    );
  });
}
