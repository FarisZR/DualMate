import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/service_request_failed.dart';
import 'package:http_client_helper/http_client_helper.dart' as http;

Future<T> withHttpCancellation<T extends Object>(
  CancellationToken? token,
  Future<T> Function(http.CancellationToken) request,
) async {
  token?.throwIfCancelled();
  final requestToken = http.CancellationToken();
  token?.setCancellationCallback(requestToken.cancel);
  try {
    return await request(requestToken).timeout(
      const Duration(seconds: 20),
      onTimeout: () {
        requestToken.cancel();
        throw ServiceRequestFailed('The server did not answer in time');
      },
    );
  } on ServiceRequestFailed {
    rethrow;
  } on http.OperationCanceledError {
    throw OperationCancelledException();
  } catch (_) {
    if (requestToken.isCanceled) throw OperationCancelledException();
    rethrow;
  } finally {
    token?.setCancellationCallback(null);
  }
}
