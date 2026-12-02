import 'dart:convert';

import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/dualis/service/parsing/parsing_utils.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/ical/ical_parser.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:http/http.dart';
import 'package:http_client_helper/http_client_helper.dart' as http;

class IcalScheduleSource extends ScheduleSource {
  final IcalParser _icalParser = IcalParser();
  final Uri? _requestUri;

  IcalScheduleSource(String url) : _requestUri = requestUriFor(url);

  @override
  bool canQuery() => _requestUri != null;

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? cancellationToken,
  ]) async {
    final uri = _requestUri;
    if (uri == null) throw EndpointUrlInvalid();
    final response = await _makeRequest(uri, cancellationToken);

    try {
      if (response.statusCode >= 300) {
        return ScheduleQueryResult(Schedule(), [
          ParseError.missingRange(
            ServiceRequestFailed(
              'Unable to load iCalendar (HTTP ${response.statusCode})',
            ),
            StackTrace.current,
          ),
        ]);
      }
      return _icalParser.parseIcal(
        utf8.decode(response.bodyBytes, allowMalformed: true),
        from: from,
        to: to,
      );
    } on ParseException catch (_) {
      rethrow;
    } catch (exception, trace) {
      throw ParseException.withInner(exception, trace);
    }
  }

  Future<Response> _makeRequest(
    Uri uri,
    CancellationToken? cancellationToken,
  ) async {
    var requestCancellationToken = http.CancellationToken();
    var token = cancellationToken ?? CancellationToken();

    try {
      token.setCancellationCallback(() {
        requestCancellationToken.cancel();
      });

      var response = await http.HttpClientHelper.get(
        uri,
        cancelToken: requestCancellationToken,
      );

      if (response == null && !requestCancellationToken.isCanceled) {
        throw ServiceRequestFailed("Http request failed!");
      }

      if (response == null) {
        throw OperationCancelledException();
      }

      return response;
    } on http.OperationCanceledError catch (_) {
      throw OperationCancelledException();
    } catch (ex) {
      if (requestCancellationToken.isCanceled) {
        throw OperationCancelledException();
      }
      rethrow;
    } finally {
      token.setCancellationCallback(null);
    }
  }

  static bool isValidUrl(String url) => requestUriFor(url) != null;

  /// Calendar apps hand out webcal links for feeds served over HTTPS.
  static Uri? requestUriFor(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.isEmpty) return null;
    return switch (uri.scheme) {
      'http' || 'https' => uri,
      'webcal' || 'webcals' => uri.replace(scheme: 'https'),
      _ => null,
    };
  }
}
