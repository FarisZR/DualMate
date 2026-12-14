import 'package:dualmate/canteen/service/canteen_request_failed.dart';
import 'package:dualmate/canteen/service/canteen_scraper.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';

void main() {
  test('converts null HTTP responses into CanteenRequestFailed', () async {
    final scraper = CanteenScraper(loadResponse: (_, __) async => null);

    await expectLater(
      scraper.loadWeek(DateTime(2026, 2, 9)),
      throwsA(
        isA<CanteenRequestFailed>()
            .having((error) => error.cause, 'cause', isNull)
            .having(
              (error) => error.toString(),
              'message',
              'Http request failed!',
            ),
      ),
    );
  });

  test('wraps HTTP loader failures as CanteenRequestFailed', () async {
    final cause = StateError('socket closed');
    final scraper = CanteenScraper(
      loadResponse: (_, __) async {
        throw cause;
      },
    );

    await expectLater(
      scraper.loadWeek(DateTime(2026, 2, 9)),
      throwsA(
        isA<CanteenRequestFailed>()
            .having((error) => error.cause, 'cause', same(cause))
            .having(
              (error) => error.toString(),
              'message',
              contains('Http request failed!: Bad state: socket closed'),
            ),
      ),
    );
  });

  test('requests the week again on every explicit load', () async {
    final requested = <Uri>[];
    final scraper = CanteenScraper(
      loadResponse: (uri, _) async {
        requested.add(uri);
        return Response('<html></html>', 200);
      },
    );

    await scraper.loadWeek(DateTime(2026, 2, 9));
    await scraper.loadWeek(DateTime(2026, 2, 11));

    expect(requested, hasLength(2));
    expect(requested.toSet().single.queryParameters['kw'], '7');
  });

  test('stops the request when the load is cancelled', () async {
    final token = CancellationToken();
    final scraper = CanteenScraper(
      loadResponse: (_, requestToken) async {
        token.cancel();
        expect(requestToken.isCanceled, isTrue);
        return null;
      },
    );

    await expectLater(
      scraper.loadWeek(DateTime(2026, 2, 9), token),
      throwsA(isA<OperationCancelledException>()),
    );
  });
}
