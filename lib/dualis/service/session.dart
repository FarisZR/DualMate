import 'package:dualmate/common/util/service_request_failed.dart';

import 'dart:convert';

import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/http_cancellation.dart';
import 'package:http/http.dart';
import 'package:http_client_helper/http_client_helper.dart' as http;

///
/// Handles cookies and provides a session. Execute your api calls with the
/// provided get and set methods.
///
class Session {
  Map<String, String> cookies = {};

  ///
  /// Execute a GET request and return the result body as string
  ///
  Future<String> get(String url, [CancellationToken? cancellationToken]) async {
    final response = await rawGet(url, cancellationToken);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ServiceRequestFailed(
        'HTTP ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }

    try {
      return utf8.decode(response.bodyBytes);
    } on FormatException catch (_) {
      return latin1.decode(response.bodyBytes);
    }
  }

  Future<Response> rawGet(String url, [CancellationToken? cancellationToken]) =>
      _request(url, cancellationToken);

  Future<Response> postForm(
    String url,
    Map<String, String> form,
    CancellationToken token,
  ) => _request(url, token, form: form);

  Future<Response> _request(
    String url,
    CancellationToken? token, {
    Map<String, String>? form,
  }) => withHttpCancellation(token, (requestToken) async {
    final uri = Uri.parse(url);
    final response = await (form == null
        ? http.HttpClientHelper.get(
            uri,
            headers: cookies,
            cancelToken: requestToken,
          )
        : http.HttpClientHelper.post(
            uri,
            body: form,
            headers: cookies,
            cancelToken: requestToken,
          ));
    if (response == null) {
      throw ServiceRequestFailed("Http request failed!");
    }
    _updateCookie(response);
    return response;
  });

  void _updateCookie(Response response) {
    String rawCookie = response.headers['set-cookie'] ?? "";
    if (rawCookie.isEmpty) return;
    int index = rawCookie.indexOf(';');

    var cookie = (index == -1) ? rawCookie : rawCookie.substring(0, index);

    cookie = cookie.replaceAll(" ", "");

    cookies['cookie'] = cookie;
  }
}
