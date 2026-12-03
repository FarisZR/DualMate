import 'dart:async';

import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/logging/diagnostic_exception_filter.dart';
import 'package:dualmate/dualis/service/dualis_authentication.dart';
import 'package:dualmate/dualis/service/dualis_scraper.dart';
import 'package:dualmate/dualis/service/dualis_service.dart';
import 'package:dualmate/dualis/service/parsing/parsing_utils.dart';
import 'package:dualmate/schedule/service/dualis/dualis_schedule_source.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:http_client_helper/http_client_helper.dart'
    show HttpClientHelper;

void _mockLogin(
  FutureOr<Response> Function() loadMainPage, {
  FutureOr<Response> Function()? loadData,
  Response Function()? loadLogout,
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
    if (request.url.path == '/logout') return loadLogout!();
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
  late DualisAuthentication authentication;
  setUp(() => authentication = DualisAuthentication());

  Future<LoginResult> signIn() =>
      authentication.login('student', 'test', CancellationToken());
  Future<String> getData([CancellationToken? token]) =>
      authentication.authenticatedGet(
        'https://dualis.dhbw.de/data',
        token ?? CancellationToken(),
      );
  final isExternalFailure = predicate<Object>(
    shouldSuppressDiagnosticsException,
  );

  test('a stalled renewal times out so later requests can renew', () {
    fakeAsync((clock) {
      final stalled = Completer<Response>();
      var logins = 0;
      var requests = 0;
      _mockLogin(
        () => ++logins == 2 ? stalled.future : Response(_validMainPage, 200),
        loadData: () => ++requests <= 3
            ? Response('Denied', 403)
            : Response('Recovered', 200),
      );
      unawaited(signIn());
      clock.flushMicrotasks();

      final firstToken = CancellationToken();
      unawaited(
        expectLater(
          getData(firstToken),
          throwsA(isA<OperationCancelledException>()),
        ),
      );
      clock.flushMicrotasks();
      expect(logins, 2);
      firstToken.cancel();
      unawaited(expectLater(getData(), throwsA(isExternalFailure)));
      clock.elapse(const Duration(seconds: 46));

      unawaited(expectLater(getData(), completion('Recovered')));
      clock.flushMicrotasks();
      expect(logins, 3);
      stalled.complete(Response('Obsolete page', 200));
      clock.flushMicrotasks();
      expect(authentication.loginState, LoginResult.LoggedIn);
    });
  });

  for (final renewFirst in [false, true]) {
    test(
      'a late HTTP failure is cancelled after logout (renew: $renewFirst)',
      () async {
        final requestStarted = Completer<void>();
        final response = Completer<Response>();
        var requests = 0;
        _mockLogin(
          () => Response(_validMainPage, 200),
          loadData: () {
            if (++requests == 1 && renewFirst) return Response('Denied', 403);
            requestStarted.complete();
            return response.future;
          },
          loadLogout: () => Response('', 200),
        );
        await signIn();
        final completed = expectLater(
          getData(),
          throwsA(isA<OperationCancelledException>()),
        );
        await requestStarted.future;
        await authentication.logout();
        response.complete(Response('Unavailable', 503));
        await completed;
      },
    );
  }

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
      expect(await signIn(), LoginResult.LoggedIn);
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

      await expectLater(signIn(), throwsA(isA<ParseException>()));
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
        throwsA(isExternalFailure),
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
    await signIn();
    authentication.dualisUrls.semesterCourseResultUrls['2026'] = '/semester';

    expect(await getData(), 'Data');
    expect(requests, 2);
    expect(
      authentication.dualisUrls.semesterCourseResultUrls['2026'],
      '/semester',
    );
  });

  for (final renewalFails in [false, true]) {
    test(
      'a rejected session can recover (renewal fails: $renewalFails)',
      () async {
        var logins = 0;
        var requests = 0;
        _mockLogin(
          () => ++logins == 2 && renewalFails
              ? Response('Unavailable', 503)
              : Response(_validMainPage, 200),
          loadData: () => ++requests <= 2
              ? Response('Denied', 403)
              : Response('Recovered', 200),
        );
        await signIn();

        await expectLater(getData(), throwsA(isExternalFailure));
        expect(
          authentication.dualisUrls.studentResultsUrl,
          endsWith('/results'),
        );
        expect(requests, renewalFails ? 1 : 2);
        expect(await getData(), 'Recovered');
        expect(logins, renewalFails ? 3 : 2);
      },
    );
  }

  for (final cancelFirst in [false, true]) {
    test(
      'parallel requests share one renewal (cancel first: $cancelFirst)',
      () async {
        final bothRequestsStarted = Completer<void>();
        final renewalStarted = Completer<void>();
        final renewalPage = Completer<Response>();
        final expiredResponses = [Completer<Response>(), Completer<Response>()];
        var logins = 0;
        var dataRequests = 0;
        _mockLogin(
          () {
            if (++logins == 1) return Response(_validMainPage, 200);
            if (!renewalStarted.isCompleted) renewalStarted.complete();
            return renewalPage.future;
          },
          loadData: () {
            final index = dataRequests++;
            if (index >= expiredResponses.length) {
              return Response('Recovered', 200);
            }
            if (index == 1) bothRequestsStarted.complete();
            return expiredResponses[index].future;
          },
        );
        await signIn();

        final firstToken = CancellationToken();
        final first = expectLater(
          getData(firstToken),
          cancelFirst
              ? throwsA(isA<OperationCancelledException>())
              : completion('Recovered'),
        );
        final second = expectLater(getData(), completion('Recovered'));
        await bothRequestsStarted.future;
        expiredResponses[0].complete(Response('Denied', 403));
        await renewalStarted.future;
        expiredResponses[1].complete(Response('Denied', 403));
        if (cancelFirst) {
          firstToken.cancel();
          await first;
        }

        renewalPage.complete(Response(_validMainPage, 200));
        await Future.wait([first, second]);
        expect(logins, 2);
        expect(dataRequests, cancelFirst ? 3 : 4);
      },
    );
  }

  test('a remote logout failure still logs out locally', () async {
    var logoutRequests = 0;
    _mockLogin(
      () => Response(_validMainPage, 200),
      loadLogout: () {
        logoutRequests++;
        return Response('Unavailable', 503);
      },
    );
    await signIn();

    await expectLater(authentication.logout(), completes);
    expect(logoutRequests, 1);
    expect(authentication.loginState, LoginResult.LoggedOut);
    expect(() => authentication.dualisUrls, throwsStateError);
  });

  test('logout invalidates an in-flight login', () async {
    final requested = Completer<void>();
    final page = Completer<Response>();
    _mockLogin(() {
      requested.complete();
      return page.future;
    });
    final login = signIn();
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
    'logout cancels a renewal and prevents a late session restore',
    () async {
      final renewalStarted = Completer<void>();
      final renewalPage = Completer<Response>();
      var logins = 0;
      _mockLogin(
        () {
          if (++logins == 1) return Response(_validMainPage, 200);
          renewalStarted.complete();
          return renewalPage.future;
        },
        loadData: () => Response('Denied', 403),
        loadLogout: () => Response('', 200),
      );
      await signIn();

      final read = expectLater(
        getData(),
        throwsA(isA<OperationCancelledException>()),
      );
      await renewalStarted.future;
      await authentication.logout();
      await read;

      renewalPage.complete(Response(_validMainPage, 200));
      expect(authentication.loginState, LoginResult.LoggedOut);
      expect(() => authentication.dualisUrls, throwsStateError);
    },
  );

  test(
    'authenticatedGet rejects requests before login with a clear state error',
    () async {
      await expectLater(
        getData(),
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
    await authentication.logout(CancellationToken());

    expect(authentication.loginState, LoginResult.LoggedOut);
  });

  test(
    'previous-credentials login fails cleanly when none were configured',
    () async {
      final result = await authentication.loginWithPreviousCredentials(
        CancellationToken(),
      );

      expect(result, LoginResult.LoginFailed);
    },
  );
}
