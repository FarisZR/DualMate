import 'package:dualmate/schedule/service/ical/ical_schedule_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('IcalScheduleSource.isValidUrl', () {
    test('accepts calendar links with a supported scheme and host', () {
      for (final url in [
        'https://example.com/calendar.ics',
        'http://example.com/calendar.ics',
        'webcal://example.com/calendar.ics',
        'WEBCALS://example.com/feed',
        '  https://example.com/feed  ',
      ]) {
        expect(IcalScheduleSource.isValidUrl(url), isTrue, reason: url);
      }
    });

    test('rejects typos, partial pastes and unsupported schemes', () {
      for (final url in [
        '',
        'not-a-calendar',
        'example.com/calendar.ics',
        'https://',
        'ftp://example.com/calendar.ics',
        'mailto:student@example.com',
        'file:///sdcard/calendar.ics',
      ]) {
        expect(IcalScheduleSource.isValidUrl(url), isFalse, reason: url);
      }
    });
  });

  test('webcal links are fetched over https', () {
    expect(
      IcalScheduleSource.requestUriFor('webcal://example.com/a.ics?x=1'),
      Uri.parse('https://example.com/a.ics?x=1'),
    );
    expect(
      IcalScheduleSource.requestUriFor('https://example.com/a.ics'),
      Uri.parse('https://example.com/a.ics'),
    );
  });

  test('an invalid stored link cannot be queried', () {
    final source = IcalScheduleSource('not-a-calendar');
    expect(source.canQuery(), isFalse);
  });
}
