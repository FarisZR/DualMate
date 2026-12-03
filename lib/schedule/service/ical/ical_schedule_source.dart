import 'dart:convert';
import 'dart:typed_data';

import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/http_cancellation.dart';
import 'package:dualmate/dualis/service/parsing/parsing_utils.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/ical/ical_parser.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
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
    final response = await withHttpCancellation(cancellationToken, (
      token,
    ) async {
      final response = await http.HttpClientHelper.get(uri, cancelToken: token);
      if (response == null) throw ServiceRequestFailed('Http request failed!');
      return response;
    });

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
        utf8.decode(_unfoldBytes(response.bodyBytes), allowMalformed: true),
        from: from,
        to: to,
      );
    } on ParseException catch (_) {
      rethrow;
    } catch (exception, trace) {
      throw ParseException.withInner(exception, trace);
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

// RFC 5545 §3.1 allows readers to recover folds inside a UTF-8 character.
Uint8List _unfoldBytes(Uint8List bytes) {
  Uint8List? unfolded;
  var length = 0;
  for (var index = 0; index < bytes.length; index++) {
    if (bytes[index] == 0x0a &&
        index + 1 < bytes.length &&
        (bytes[index + 1] == 0x20 || bytes[index + 1] == 0x09)) {
      if (unfolded == null) {
        unfolded = Uint8List(bytes.length)..setRange(0, index, bytes);
        length = index;
      }
      if (index > 0 && bytes[index - 1] == 0x0d) length--;
      index++;
    } else if (unfolded != null) {
      unfolded[length++] = bytes[index];
    }
  }
  return unfolded == null ? bytes : Uint8List.sublistView(unfolded, 0, length);
}
