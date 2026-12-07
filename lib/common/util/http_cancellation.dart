import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:http_client_helper/http_client_helper.dart' as http;

Future<T> withHttpCancellation<T extends Object>(
  CancellationToken? token,
  Future<T> Function(http.CancellationToken) request,
) async {
  token?.throwIfCancelled();
  final requestToken = http.CancellationToken();
  token?.setCancellationCallback(requestToken.cancel);
  try {
    return await request(requestToken);
  } on http.OperationCanceledError {
    throw OperationCancelledException();
  } catch (_) {
    if (requestToken.isCanceled) throw OperationCancelledException();
    rethrow;
  } finally {
    token?.setCancellationCallback(null);
  }
}
