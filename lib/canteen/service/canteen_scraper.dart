import 'dart:isolate';

import 'package:dualmate/canteen/model/daily_menu.dart';
import 'package:dualmate/canteen/service/canteen_parser.dart';
import 'package:dualmate/canteen/service/canteen_request_failed.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:http/http.dart';
import 'package:http_client_helper/http_client_helper.dart' as http;

typedef CanteenResponseLoader = Future<Response?> Function(
  Uri uri,
  http.CancellationToken cancellationToken,
);

/// Loads the Studierendenwerk Karlsruhe menu. [CanteenProvider] decides when a
/// week is fresh enough, so every call requests the page again.
class CanteenScraper {
  final CanteenResponseLoader _loadResponse;

  CanteenScraper({CanteenResponseLoader? loadResponse})
    : _loadResponse = loadResponse ?? _defaultLoadResponse;

  Future<List<DailyMenu>> loadWeek(
    DateTime date, [
    CancellationToken? cancellationToken,
  ]) async {
    final uri = Uri.https(
      "www.sw-ka.de",
      "/de/hochschulgastronomie/speiseplan/mensa_erzberger/",
      {"kw": _isoWeekNumber(date).toString()},
    );
    final response = await loadCanteenResponse(
      cancellationToken,
      "Http request failed!",
      (token) => _loadResponse(uri, token),
    );

    return _parseInIsolate(response.body);
  }

  Future<List<DailyMenu>> _parseInIsolate(String html) async {
    try {
      return await Isolate.run(() => CanteenParser().parseWeeklyMenu(html));
    } catch (e, st) {
      // Fallback to main thread parse if isolate spawn fails; surface last-good cache upstream.
      print("Canteen parse isolate failed: $e\n$st");
      return CanteenParser().parseWeeklyMenu(html);
    }
  }

  int _isoWeekNumber(DateTime date) {
    var thursday = date.add(Duration(days: 4 - date.weekday));
    var firstThursday = DateTime(thursday.year, 1, 4);
    var firstWeekStart = firstThursday.subtract(
      Duration(days: firstThursday.weekday - 1),
    );

    return 1 + (thursday.difference(firstWeekStart).inDays / 7).floor();
  }

  static Future<Response?> _defaultLoadResponse(
    Uri uri,
    http.CancellationToken cancellationToken,
  ) {
    return http.HttpClientHelper.get(uri, cancelToken: cancellationToken);
  }
}
