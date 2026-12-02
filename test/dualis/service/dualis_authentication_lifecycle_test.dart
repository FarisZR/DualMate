import 'dart:async';

import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/logging/diagnostic_exception_filter.dart';
import 'package:dualmate/dualis/service/dualis_authentication.dart';
import 'package:dualmate/dualis/service/dualis_scraper.dart';
import 'package:dualmate/dualis/service/dualis_service.dart';
import 'package:dualmate/dualis/service/parsing/parsing_utils.dart';
import 'package:dualmate/schedule/service/dualis/dualis_schedule_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:http_client_helper/http_client_helper.dart'
    show HttpClientHelper;

void _mockLogin(
  FutureOr<Response> Function() loadMainPage, {
  Response Function()? loadData,
}) {
  final original = HttpClientHelper.httpClient;
  final client = MockClient((request) async {
    if (request.method == 'POST') {
      return Response('', 200, headers: {'refresh': '0; URL=/redirect'});
    }
    if (request.url.path == '/redirect') {
      return Response('<a href="/main">Startseite</a>', 200);
    }
    if (request.url.path == '/data') return loadData!();
    expect(request.url.path, '/main');
    return loadMainPage();
  });
  HttpClientHelper.setClient(client);
  addTearDown(() {
    HttpClientHelper.setClient(original);
    client.close();
  });
}

const _validMainPage = '''
<a class="link000307" href="/courses">Courses</a>
<a class="link000310" href="/results">Results</a>
<a class="link000031" href="/schedule">Schedule</a>
<a id="logoutButton" href="/logout">Logout</a>
''';

void main() {
  for (final (status, page) in [
    (503, '<html>Maintenance</html>'),
    (200, '<html>Timeout! Bitte melden Sie sich erneut</html>'),
    (200, '<html>Zugang verweigert</html>'),
  ]) {
    test('HTTP $status login interruption leaves no active session', () async {
      var first = true;
      _mockLogin(() {
        if (first) {
          first = false;
          return Response(_validMainPage, 200);
        }
        return Response(page, status);
      });
      final authentication = DualisAuthentication();
      expect(
        await authentication.login('student', 'test', CancellationToken()),
        LoginResult.LoggedIn,
      );
      final result = await authentication.loginWithPreviousCredentials(
        CancellationToken(),
      );

      expect(result, LoginResult.LoginFailed);
      expect(() => authentication.dualisUrls, throwsStateError);
    });
  }

  test(
    'an unrecognized main page remains a parser error with no session',
    () async {
      _mockLogin(() => Response('<html>Unexpected page</html>', 200));
      final authentication = DualisAuthentication();

      await expectLater(
        authentication.login('student', 'test', CancellationToken()),
        throwsA(isA<ParseException>()),
      );
      expect(authentication.loginState, LoginResult.LoginFailed);
      expect(() => authentication.dualisUrls, throwsStateError);
    },
  );

  test(
    'the schedule source classifies a refused login as an external failure',
    () async {
      _mockLogin(() => Response('unavailable', 503));
      final scraper = DualisScraper()..setLoginCredentials('student', 'test');
      final source = DualisScheduleSource(scraper);

      await expectLater(
        source.querySchedule(DateTime(2026, 12), DateTime(2027)),
        throwsA(predicate<Object>(shouldSuppressDiagnosticsException)),
      );
    },
  );

  test('an HTTP 403 can renew the session and retry the request', () async {
    var requests = 0;
    _mockLogin(
      () => Response(_validMainPage, 200),
      loadData: () =>
          ++requests == 1 ? Response('Denied', 403) : Response('Data', 200),
    );
    final authentication = DualisAuthentication();
    await authentication.login('student', 'test', CancellationToken());

    expect(
      await authentication.authenticatedGet(
        'https://dualis.dhbw.de/data',
        CancellationToken(),
      ),
      'Data',
    );
    expect(requests, 2);
  });

  test('a rejected renewed session stays logged out of Dualis', () async {
    var requests = 0;
    _mockLogin(
      () => Response(_validMainPage, 200),
      loadData: () {
        requests++;
        return Response('Denied', 403);
      },
    );
    final authentication = DualisAuthentication();
    await authentication.login('student', 'test', CancellationToken());

    await expectLater(
      authentication.authenticatedGet(
        'https://dualis.dhbw.de/data',
        CancellationToken(),
      ),
      throwsA(predicate<Object>(shouldSuppressDiagnosticsException)),
    );
    expect(authentication.loginState, LoginResult.LoginFailed);
    expect(requests, 2);
  });

  test('logout invalidates an in-flight login', () async {
    final requested = Completer<void>();
    final page = Completer<Response>();
    _mockLogin(() {
      requested.complete();
      return page.future;
    });
    final authentication = DualisAuthentication();
    final login = authentication.login('student', 'test', CancellationToken());
    final expectation = expectLater(
      login,
      throwsA(isA<OperationCancelledException>()),
    );
    await requested.future;

    await authentication.logout();
    page.complete(Response(_validMainPage, 200));
    await expectation;
    expect(authentication.loginState, LoginResult.LoggedOut);
  });

  test(
    'authenticatedGet rejects requests before login with a clear state error',
    () async {
      final authentication = DualisAuthentication();

      await expectLater(
        authentication.authenticatedGet(
          'https://dualis.dhbw.de/test',
          CancellationToken(),
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('authenticated session'),
          ),
        ),
      );
    },
  );

  test('logout before login is safe and remains logged out', () async {
    final authentication = DualisAuthentication();

    await authentication.logout(CancellationToken());

    expect(authentication.loginState, LoginResult.LoggedOut);
  });

  test(
    'previous-credentials login fails cleanly when none were configured',
    () async {
      final authentication = DualisAuthentication();

      final result = await authentication.loginWithPreviousCredentials(
        CancellationToken(),
      );

      expect(result, LoginResult.LoginFailed);
    },
  );
}
