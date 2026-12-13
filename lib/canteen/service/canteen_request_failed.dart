import 'package:dualmate/common/logging/diagnostic_exception_filter.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/http_cancellation.dart';
import 'package:http_client_helper/http_client_helper.dart' as http;

class CanteenRequestFailed
    implements
        Exception,
        ExpectedExternalFailure,
        DiagnosticExceptionWithCause {
  final String message;
  final Object? cause;
  final StackTrace? trace;

  CanteenRequestFailed(this.message, [this.cause, this.trace]);

  @override
  Object? get diagnosticCause => cause;

  @override
  String toString() {
    final cause = this.cause;
    if (cause == null) {
      return message;
    }
    return "$message: $cause\n${trace?.toString() ?? ""}";
  }
}

/// Runs a cancellable canteen request. A missing response or a loader failure
/// becomes [CanteenRequestFailed] with [failureMessage], unless it was cancelled.
Future<T> loadCanteenResponse<T extends Object>(
  CancellationToken? cancellationToken,
  String failureMessage,
  Future<T?> Function(http.CancellationToken token) load,
) => withHttpCancellation(cancellationToken, (token) async {
  final T? response;
  try {
    response = await load(token);
  } on http.OperationCanceledError {
    rethrow;
  } on CanteenRequestFailed {
    rethrow;
  } catch (ex, trace) {
    throw CanteenRequestFailed(failureMessage, ex, trace);
  }
  if (response == null) throw CanteenRequestFailed(failureMessage);
  return response;
});
