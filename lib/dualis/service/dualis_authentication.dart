import 'dart:async';

import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/dualis/service/dualis_service.dart';
import 'package:dualmate/dualis/service/dualis_website_model.dart';
import 'package:dualmate/dualis/service/parsing/access_denied_extract.dart';
import 'package:dualmate/dualis/service/parsing/login_redirect_url_extract.dart';
import 'package:dualmate/dualis/service/parsing/timeout_extract.dart';
import 'package:dualmate/dualis/service/parsing/urls_from_main_page_extract.dart';
import 'package:dualmate/dualis/service/session.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:http/http.dart';

typedef _AuthenticatedSession = ({
  Session client,
  DualisUrls urls,
  String authToken,
});

///
/// This class handles the dualis authentication. To make api calls first login
/// with the username and password and then use the [authenticatedGet] method.
///
class DualisAuthentication {
  static const _renewalTimeout = Duration(seconds: 45);

  final RegExp _tokenRegex = RegExp("ARGUMENTS=-N([0-9]{15})");

  Credentials? _credentials;

  DualisUrls get dualisUrls =>
      _session?.urls ??
      (throw StateError(
        'Dualis URLs are unavailable before a successful login.',
      ));

  _AuthenticatedSession? _session;
  int _sessionGeneration = 0;
  ({CancellationToken token, Future<_AuthenticatedSession?> future})? _renewal;

  LoginResult _signedOutState = LoginResult.LoggedOut;
  LoginResult get loginState =>
      _session == null ? _signedOutState : LoginResult.LoggedIn;

  Future<LoginResult> login(
    String username,
    String password,
    CancellationToken cancellationToken,
  ) async {
    cancellationToken.throwIfCancelled();
    _clearSession(LoginResult.LoginFailed);
    final generation = _sessionGeneration;
    final credentials = _credentials = Credentials(username, password);
    await _openSession(credentials, generation, cancellationToken);
    _checkSessionCurrent(generation, cancellationToken);
    return loginState;
  }

  Future<_AuthenticatedSession?> _openSession(
    Credentials credentials,
    int generation,
    CancellationToken token,
  ) async {
    final client = Session();
    try {
      final urls = await _loadLoginUrls(client, credentials, token);
      _checkSessionCurrent(generation, token);
      if (urls == null) return null;

      if (_session case final previous?) {
        urls.semesterCourseResultUrls.addAll(
          previous.urls.semesterCourseResultUrls,
        );
      }
      return _session = (
        client: client,
        urls: urls,
        authToken: _tokenRegex.firstMatch(urls.mainPageUrl)?.group(1) ?? '',
      );
    } on ServiceRequestFailed {
      _checkSessionCurrent(generation, token);
      return null;
    }
  }

  Future<DualisUrls?> _loadLoginUrls(
    Session session,
    Credentials credentials,
    CancellationToken cancellationToken,
  ) async {
    final loginResponse = await _makeLoginRequest(
      session,
      credentials,
      cancellationToken,
    );
    final refreshHeader = loginResponse.headers['refresh'];
    if (loginResponse.statusCode != 200 || refreshHeader == null) return null;

    final extractor = LoginRedirectUrlExtract();
    final redirectUrl = extractor.getUrlFromHeader(
      refreshHeader,
      dualisEndpoint,
    );
    if (redirectUrl == null) return null;

    final redirectPage = await session.get(redirectUrl, cancellationToken);
    final mainPageUrl = extractor.readRedirectUrl(redirectPage, dualisEndpoint);
    if (mainPageUrl == null || mainPageUrl.isEmpty) return null;

    final mainPage = await session.get(mainPageUrl, cancellationToken);
    if (_isUnauthenticatedPage(mainPage)) return null;
    final urls = DualisUrls()..mainPageUrl = mainPageUrl;
    UrlsFromMainPageExtract().parseMainPage(mainPage, urls, dualisEndpoint);
    return urls;
  }

  Future<Response> _makeLoginRequest(
    Session session,
    Credentials credentials,
    CancellationToken cancellationToken,
  ) {
    var loginUrl = dualisEndpoint + "/scripts/mgrqispi.dll";

    var data = {
      "usrname": credentials.username,
      "pass": credentials.password,
      "APPNAME": "CampusNet",
      "PRGNAME": "LOGINCHECK",
      "ARGUMENTS": "clino,usrname,pass,menuno,menu_type,browser,platform",
      "clino": "000000000000001",
      "menuno": "000324",
      "menu_type": "classic",
      "browser": "",
      "platform": "",
    };

    return session.postForm(loginUrl, data, cancellationToken);
  }

  bool _isUnauthenticatedPage(String body) =>
      TimeoutExtract().isTimeoutErrorPage(body) ||
      AccessDeniedExtract().isAccessDeniedPage(body);

  ///
  /// Use this method to make GET requests to the dualis service.
  ///
  /// This method handles the authentication cookie and token. If the session
  /// timed out, it will renew the session by logging in again
  ///
  Future<String> authenticatedGet(
    String url,
    CancellationToken cancellationToken,
  ) async {
    final generation = _sessionGeneration;
    final session = _session;
    if (session == null) {
      throw StateError('Dualis request requires an authenticated session.');
    }

    cancellationToken.throwIfCancelled();
    final result = await _getAuthenticatedPage(
      session,
      url,
      generation,
      cancellationToken,
    );
    if (result != null) return result;

    final renewedSession = identical(session.client, _session?.client)
        ? await _waitForRenewal(_renewSession(generation), cancellationToken)
        : _session;
    _checkSessionCurrent(generation, cancellationToken);
    if (renewedSession == null) {
      throw ServiceRequestFailed('Dualis session could not be renewed');
    }

    final renewedPage = await _getAuthenticatedPage(
      renewedSession,
      url,
      generation,
      cancellationToken,
    );
    if (renewedPage != null) return renewedPage;
    throw ServiceRequestFailed('Dualis rejected the renewed session');
  }

  Future<_AuthenticatedSession?> _renewSession(int generation) async {
    final existing = _renewal;
    if (existing != null) return existing.future;

    final credentials = _credentials;
    if (credentials == null || !credentials.allFieldsFilled()) return null;

    final token = CancellationToken();
    final future = _openSession(credentials, generation, token).timeout(
      _renewalTimeout,
      onTimeout: () {
        token.cancel();
        return null;
      },
    );
    _renewal = (token: token, future: future);
    try {
      return await future;
    } finally {
      if (identical(_renewal?.token, token)) _renewal = null;
    }
  }

  Future<_AuthenticatedSession?> _waitForRenewal(
    Future<_AuthenticatedSession?> renewal,
    CancellationToken token,
  ) async {
    // Cancel this wait without cancelling the other requests' renewal.
    final cancelled = Completer<_AuthenticatedSession?>();
    token.setCancellationCallback(() {
      if (!cancelled.isCompleted) {
        cancelled.completeError(OperationCancelledException());
      }
    });
    try {
      return await Future.any([renewal, cancelled.future]);
    } finally {
      token.setCancellationCallback(null);
    }
  }

  Future<String?> _getAuthenticatedPage(
    _AuthenticatedSession session,
    String url,
    int generation,
    CancellationToken token,
  ) async {
    final String page;
    try {
      page = await session.client.get(
        url.replaceFirst(_tokenRegex, 'ARGUMENTS=-N${session.authToken}'),
        token,
      );
    } catch (error) {
      _checkSessionCurrent(generation, token);
      if (error is ServiceRequestFailed &&
          (error.statusCode == 401 || error.statusCode == 403))
        return null;
      rethrow;
    }
    _checkSessionCurrent(generation, token);
    return _isUnauthenticatedPage(page) ? null : page;
  }

  Future<void> logout([CancellationToken? cancellationToken]) async {
    final session = _session;
    _clearSession(LoginResult.LoggedOut);
    try {
      await session?.client.rawGet(session.urls.logoutUrl, cancellationToken);
    } on ServiceRequestFailed {
      // Local logout succeeds even when the expired session cannot be revoked.
    }
  }

  void _clearSession(LoginResult state) {
    _sessionGeneration++;
    _renewal?.token.cancel();
    _renewal = null;
    _session = null;
    _signedOutState = state;
  }

  void _checkSessionCurrent(int generation, CancellationToken token) {
    token.throwIfCancelled();
    if (generation != _sessionGeneration) throw OperationCancelledException();
  }

  void setLoginCredentials(String username, String password) {
    final current = _credentials;
    if (current?.username == username && current?.password == password) return;
    _clearSession(LoginResult.LoggedOut);
    _credentials = Credentials(username, password);
  }

  Future<LoginResult> loginWithPreviousCredentials(
    CancellationToken cancellationToken,
  ) async {
    final credentials = _credentials;
    if (credentials == null || !credentials.allFieldsFilled()) {
      _clearSession(LoginResult.LoginFailed);
      return LoginResult.LoginFailed;
    }

    return login(credentials.username, credentials.password, cancellationToken);
  }
}
