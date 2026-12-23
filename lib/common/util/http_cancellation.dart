import 'dart:async';

import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/service_request_failed.dart';
import 'package:http_client_helper/http_client_helper.dart' as http;

/// A server that accepts the connection but never answers would otherwise
/// keep the page loading forever.
const Duration httpRequestTimeout = Duration(seconds: 20);

/// Runs [request] until it completes, [token] is cancelled, or [timeout] has
/// passed. A timeout aborts the request like any other failed one.
Future<T> withHttpCancellation<T extends Object>(
  CancellationToken? token,
  Future<T> Function(http.CancellationToken) request, {
  Duration timeout = httpRequestTimeout,
}) async {
  token?.throwIfCancelled();
  final requestToken = http.CancellationToken();
  token?.setCancellationCallback(requestToken.cancel);
  var timedOut = false;
  final timer = Timer(timeout, () {
    timedOut = true;
    requestToken.cancel();
  });
  try {
    return await request(requestToken);
  } catch (error) {
    if (timedOut && !(token?.isCancelled() ?? false)) {
      throw ServiceRequestFailed('The server did not answer in time');
    }
    if (error is http.OperationCanceledError || requestToken.isCanceled) {
      throw OperationCancelledException();
    }
    rethrow;
  } finally {
    timer.cancel();
    token?.setCancellationCallback(null);
  }
}
