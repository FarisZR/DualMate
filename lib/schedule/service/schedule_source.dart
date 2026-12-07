import 'package:dualmate/common/logging/diagnostic_exception_filter.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';

abstract class ScheduleSource {
  ///
  /// Queries the schedule from the implemented service. The resulting schedule
  /// contains all entries between the `from` and `to` date.
  /// When a `cancellationToken` is provided the operation may be cancelled.
  /// Returns a future which gives the updated schedule or throws an exception
  /// if an error happened or the operation was cancelled
  ///
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? cancellationToken,
  ]);

  bool canQuery();
}

class ScheduleQueryFailedException
    implements Exception, DiagnosticExceptionWithCause {
  final dynamic innerException;
  final StackTrace? trace;

  ScheduleQueryFailedException(this.innerException, [this.trace]);

  @override
  Object? get diagnosticCause =>
      innerException is Object ? innerException as Object : null;

  @override
  String toString() {
    return (innerException?.toString() ?? "") +
        "\n" +
        (trace?.toString() ?? "");
  }
}

class ServiceRequestFailed implements Exception, ExpectedExternalFailure {
  final String message;
  final int? statusCode;

  ServiceRequestFailed(this.message, {this.statusCode});

  @override
  String toString() {
    return message;
  }
}

class EndpointUrlInvalid implements Exception {}
