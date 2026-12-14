import 'package:dualmate/common/logging/diagnostic_exception_filter.dart';

/// A remote service could not be reached or answered with an error.
class ServiceRequestFailed implements Exception, ExpectedExternalFailure {
  final String message;
  final int? statusCode;

  ServiceRequestFailed(this.message, {this.statusCode});

  @override
  String toString() {
    return message;
  }
}
