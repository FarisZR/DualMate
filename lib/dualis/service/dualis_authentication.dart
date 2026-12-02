import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/dualis/service/dualis_service.dart';
import 'package:dualmate/dualis/service/dualis_website_model.dart';
import 'package:dualmate/dualis/service/parsing/access_denied_extract.dart';
import 'package:dualmate/dualis/service/parsing/login_redirect_url_extract.dart';
import 'package:dualmate/dualis/service/parsing/timeout_extract.dart';
import 'package:dualmate/dualis/service/parsing/urls_from_main_page_extract.dart';
import 'package:dualmate/dualis/service/session.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:http/http.dart';

///
/// This class handles the dualis authentication. To make api calls first login
/// with the username and password and then use the [authenticatedGet] method.
///
class DualisAuthentication {
  final RegExp _tokenRegex = RegExp("ARGUMENTS=-N([0-9]{15})");

  String? _username;
  String? _password;

  DualisUrls? _dualisUrls;
  DualisUrls get dualisUrls =>
      _dualisUrls ??
      (throw StateError(
        'Dualis URLs are unavailable before a successful login.',
      ));

  String _authToken = "";
  Session? _session;
  int _sessionGeneration = 0;

  LoginResult _loginState = LoginResult.LoggedOut;
  LoginResult get loginState => _loginState;

  Future<LoginResult> login(
    String username,
    String password,
    CancellationToken cancellationToken,
  ) async {
    _clearSession(LoginResult.LoginFailed);
    final generation = _sessionGeneration;
    _username = username;
    _password = password;

    final session = Session();
    try {
      final urls = await _loadLoginUrls(
        session,
        username,
        password,
        cancellationToken,
      );
      _checkLoginCurrent(generation, cancellationToken);
      if (urls != null) {
        _dualisUrls = urls;
        _authToken = _tokenRegex.firstMatch(urls.mainPageUrl)?.group(1) ?? '';
        _session = session;
        _loginState = LoginResult.LoggedIn;
      }
    } on ServiceRequestFailed {
      _checkLoginCurrent(generation, cancellationToken);
    }
    return loginState;
  }

  Future<DualisUrls?> _loadLoginUrls(
    Session session,
    String username,
    String password,
    CancellationToken cancellationToken,
  ) async {
    final loginResponse = await _makeLoginRequest(
      session,
      username,
      password,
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
    String user,
    String password,
    CancellationToken cancellationToken,
  ) {
    var loginUrl = dualisEndpoint + "/scripts/mgrqispi.dll";

    var data = {
      "usrname": user,
      "pass": password,
      "APPNAME": "CampusNet",
      "PRGNAME": "LOGINCHECK",
      "ARGUMENTS": "clino,usrname,pass,menuno,menu_type,browser,platform",
      "clino": "000000000000001",
      "menuno": "000324",
      "menu_type": "classic",
      "browser": "",
      "platform": "",
    };

    return session.rawPost(loginUrl, data, cancellationToken);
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
    final session = _session;
    if (_loginState != LoginResult.LoggedIn || session == null) {
      throw StateError('Dualis request requires an authenticated session.');
    }

    final result = await _getAuthenticatedPage(session, url, cancellationToken);
    if (result != null) return result;

    if (identical(session, _session)) {
      await loginWithPreviousCredentials(cancellationToken);
    }
    final renewedSession = _session;
    if (renewedSession == null) {
      throw ServiceRequestFailed('Dualis session could not be renewed');
    }

    final renewedPage = await _getAuthenticatedPage(
      renewedSession,
      url,
      cancellationToken,
    );
    if (renewedPage != null) return renewedPage;
    if (identical(renewedSession, _session)) {
      _clearSession(LoginResult.LoginFailed);
    }
    throw ServiceRequestFailed('Dualis rejected the renewed session');
  }

  Future<String?> _getAuthenticatedPage(
    Session session,
    String url,
    CancellationToken token,
  ) async {
    try {
      final page = await session.get(_fillUrlWithAuthToken(url), token);
      token.throwIfCancelled();
      return _isUnauthenticatedPage(page) ? null : page;
    } on ServiceRequestFailed catch (error) {
      token.throwIfCancelled();
      if (error.statusCode == 401 || error.statusCode == 403) return null;
      rethrow;
    }
  }

  Future<void> logout([CancellationToken? cancellationToken]) async {
    final wasLoggedIn = _loginState == LoginResult.LoggedIn;
    final session = _session;
    final urls = _dualisUrls;

    Future<String>? logoutRequest;
    if (wasLoggedIn && session != null && urls != null) {
      logoutRequest = session.get(
        urls.logoutUrl,
        cancellationToken ?? CancellationToken(),
      );
    }

    _clearSession(LoginResult.LoggedOut);
    await logoutRequest;
  }

  void _clearSession(LoginResult state) {
    _sessionGeneration++;
    _session = null;
    _dualisUrls = null;
    _authToken = '';
    _loginState = state;
  }

  void _checkLoginCurrent(int generation, CancellationToken token) {
    token.throwIfCancelled();
    if (generation != _sessionGeneration) throw OperationCancelledException();
  }

  ///
  /// The dualis urls contain an authentication token which changes with every new login.
  /// When an api call is made with an old authentication token it will result in a
  /// permission denied error. So before every api call you have to fill in the
  /// updated api token
  ///
  String _fillUrlWithAuthToken(String url) {
    var match = _tokenRegex.firstMatch(url);
    if (match != null) {
      return url.replaceRange(
        match.start,
        match.end,
        "ARGUMENTS=-N$_authToken",
      );
    }

    return url;
  }

  void setLoginCredentials(String username, String password) {
    _username = username;
    _password = password;
  }

  Future<LoginResult> loginWithPreviousCredentials(
    CancellationToken cancellationToken,
  ) async {
    final username = _username;
    final password = _password;
    if (username == null ||
        username.isEmpty ||
        password == null ||
        password.isEmpty) {
      _clearSession(LoginResult.LoginFailed);
      return _loginState;
    }

    return await login(username, password, cancellationToken);
  }
}
