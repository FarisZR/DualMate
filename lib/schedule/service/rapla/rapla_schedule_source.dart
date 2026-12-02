import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/dualis/service/parsing/parsing_utils.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/rapla/rapla_response_parser.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:http/http.dart';
import 'package:http_client_helper/http_client_helper.dart' as http;

class RaplaScheduleSource extends ScheduleSource {
  final RaplaResponseParser responseParser = RaplaResponseParser();

  String raplaUrl;

  RaplaScheduleSource({String? raplaUrl}) : raplaUrl = raplaUrl ?? "";

  void setEndpointUrl(String url) {
    raplaUrl = url;
  }

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? cancellationToken,
  ]) async {
    var token = cancellationToken ?? CancellationToken();
    DateTime current = toDayOfWeek(from, DateTime.monday);

    var schedule = Schedule();
    var allErrors = <ParseError>[];

    var didChangeMonth = false;
    var lastPageWasMonth = false;

    while ((to.isAfter(current) && !token.isCancelled()) || didChangeMonth) {
      // The extra page after a month change starts after the requested range.
      // A week page before it already covered the whole week, a month page
      // only its own month.
      final insideRequest =
          to.isAfter(current) ||
          (lastPageWasMonth &&
              to.isAfter(DateTime(current.year, current.month)));
      ParseError scoped(ParseError error) =>
          insideRequest ? error : error.outsideRequestedRange();
      try {
        var (weekSchedule, isMonth) = await _fetchRaplaSource(current, token);
        lastPageWasMonth = isMonth;

        schedule.merge(weekSchedule.schedule);

        allErrors.addAll(weekSchedule.errors.map(scoped));
      } on OperationCancelledException {
        rethrow;
      } on ParseException catch (ex, trace) {
        allErrors.add(scoped(ParseError.missingRange(ex, trace)));
      } catch (e, trace) {
        if (!insideRequest) {
          allErrors.add(ParseError(e, trace));
        } else {
          throw ScheduleQueryFailedException(e, trace);
        }
      }

      var currentMonth = current.month;
      current = toNextWeek(current);
      var nextMonth = current.month;

      // Some rapla instances only return the dates in the current month.
      // If the month changes in the middle of a week only half the week is
      // queried. Thus, if the month changes try to query the second half of the
      // week which is in a different month
      didChangeMonth = currentMonth != nextMonth;
    }

    if (token.isCancelled()) throw OperationCancelledException();

    schedule = schedule.trim(from, to);

    return ScheduleQueryResult(schedule, allErrors);
  }

  Future<(ScheduleQueryResult, bool isMonth)> _fetchRaplaSource(
    DateTime date,
    CancellationToken cancellationToken,
  ) async {
    var requestUri = buildRequestUri(date);

    var response = await _makeRequest(requestUri, cancellationToken);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      return (
        ScheduleQueryResult(Schedule(), [
          ParseError.missingRange(
            ServiceRequestFailed(
              'Unable to load Rapla (HTTP ${response.statusCode})',
            ),
            StackTrace.current,
          ),
        ]),
        false,
      );
    }

    try {
      var schedule = responseParser.parseSchedule(
        response.body,
        requestedMonday: date,
      );

      schedule.schedule.urls.add(requestUri.toString());

      final body = response.body;
      // The parser reads a week table first, like this check.
      final isMonth =
          !body.contains('week_table') && body.contains('month_table');
      return (schedule, isMonth);
    } on ParseException catch (_) {
      rethrow;
    } catch (exception, trace) {
      throw ParseException.withInner(exception, trace);
    }
  }

  ///
  /// There are several valid url formats depending on the rapla configuration
  /// which is used.
  /// Possible formats are:
  /// - <rapla_url>?key=XXXXXXXXXX
  /// - <rapla_url>?key=XXXXXXXXXX&salt=XXXXX&allocatable_id=XXXXXX
  /// - <rapla_url>?user=XXXXXXXXXX&file=XXXXX&page=XXXXXX
  /// - <rapla_url>/calendar?user=XXXXXXXXXX&file=XXXXX
  ///
  Uri buildRequestUri(DateTime date) {
    var normalizedUrl = raplaUrl;

    if (!normalizedUrl.startsWith("http://") &&
        !normalizedUrl.startsWith("https://")) {
      normalizedUrl = "https://$normalizedUrl";
    }

    var uri = Uri.parse(normalizedUrl);

    Map<String, String> parameters = Map<String, String>.from(
      uri.queryParameters,
    );

    parameters["day"] = date.day.toString();
    parameters["month"] = date.month.toString();
    parameters["year"] = date.year.toString();

    return uri.replace(queryParameters: parameters);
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

      if (response == null &&
          !requestCancellationToken.isCanceled &&
          uri.scheme == "http") {
        var httpsUri = uri.replace(scheme: "https");
        response = await http.HttpClientHelper.get(
          httpsUri,
          cancelToken: requestCancellationToken,
        );

        if (response == null && !requestCancellationToken.isCanceled) {
          throw ServiceRequestFailed(
            "Http request failed for $uri (https fallback $httpsUri)",
          );
        }
      }

      if (response == null && !requestCancellationToken.isCanceled) {
        throw ServiceRequestFailed("Http request failed for $uri");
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

  @override
  bool canQuery() {
    return isValidUrl(raplaUrl);
  }

  static bool isValidUrl(String url) {
    Uri uri;

    try {
      uri = Uri.parse(url);
    } catch (e) {
      return false;
    }

    bool hasKeyParameter = uri.queryParameters.containsKey("key");
    bool hasUserParameter = uri.queryParameters.containsKey("user");
    bool hasFileParameter = uri.queryParameters.containsKey("file");
    bool hasPageParameter = uri.queryParameters.containsKey("page");

    bool hasAllocatableId = uri.queryParameters.containsKey("allocatable_id");
    bool hasSalt = uri.queryParameters.containsKey("salt");

    if (hasUserParameter &&
        hasFileParameter &&
        (hasPageParameter || uri.path.endsWith("/calendar"))) {
      return true;
    }

    if (hasSalt && hasAllocatableId && hasKeyParameter) {
      return true;
    }

    if (hasKeyParameter) {
      return true;
    }

    return false;
  }
}

enum FailureReason { Success, RequestError, ParseError }

class ScheduleOrFailure {
  final FailureReason reason;
  final Schedule? schedule;
  final Object? exception;
  final StackTrace? trace;

  bool get success => reason == FailureReason.Success;

  ScheduleOrFailure.success(this.schedule)
    : reason = FailureReason.Success,
      exception = null,
      trace = null;

  ScheduleOrFailure.failParseError(this.exception, this.trace)
    : reason = FailureReason.ParseError,
      schedule = null;

  ScheduleOrFailure.failRequestError(this.exception, this.trace)
    : reason = FailureReason.RequestError,
      schedule = null;
}
