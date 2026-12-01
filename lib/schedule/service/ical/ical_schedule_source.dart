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
  String _url = "";

  void setIcalUrl(String url) {
    _url = url.trim();
  }

  @override
  bool canQuery() {
    return isValidUrl(_url);
  }

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? cancellationToken,
  ]) async {
    var response = await _makeRequest(_url, cancellationToken);

    try {
      var body = utf8.decode(response.bodyBytes, allowMalformed: true);
      // Error pages, captive portals and cut-off downloads are not an empty
      // calendar.
      if (response.statusCode >= 300 || !_isWholeCalendar(body)) {
        return ScheduleQueryResult(Schedule(), [
          ParseError.missingRange(
            'iCal response ${response.statusCode} contains no calendar',
            StackTrace.current,
          ),
        ]);
      }
      var schedule = _icalParser.parseIcal(body, from: from, to: to);

      return ScheduleQueryResult(
        schedule.schedule.trim(from, to),
        schedule.errors,
      );
    } on ParseException catch (_) {
      rethrow;
    } catch (exception, trace) {
      throw ParseException.withInner(exception, trace);
    }
  }

  static bool _isWholeCalendar(String body) {
    int count(String line) =>
        RegExp('^$line\\r?\$', multiLine: true).allMatches(body).length;
    return count('BEGIN:VCALENDAR') > 0 &&
        body.trimRight().endsWith('END:VCALENDAR') &&
        count('BEGIN:VEVENT') == count('END:VEVENT');
  }

  Future<Response> _makeRequest(
    String url,
    CancellationToken? cancellationToken,
  ) async {
    url = httpUrlFor(url);

    var requestCancellationToken = http.CancellationToken();
    var token = cancellationToken ?? CancellationToken();

    try {
      token.setCancellationCallback(() {
        requestCancellationToken.cancel();
      });

      var response = await http.HttpClientHelper.get(
        Uri.parse(url),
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

  static const Set<String> supportedSchemes = {
    'http',
    'https',
    'webcal',
    'webcals',
  };

  /// A calendar link must name a supported scheme and a host. A typo or an
  /// incomplete paste (`not-a-calendar`) is rejected instead of being fetched
  /// and reported as a connection problem.
  static bool isValidUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    return supportedSchemes.contains(uri.scheme.toLowerCase()) &&
        uri.host.isNotEmpty;
  }

  /// Calendar apps hand out `webcal://` links; they are plain HTTPS feeds.
  static String httpUrlFor(String url) {
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return trimmed;
    return switch (uri.scheme.toLowerCase()) {
      'webcal' || 'webcals' => uri.replace(scheme: 'https').toString(),
      _ => trimmed,
    };
  }
}
