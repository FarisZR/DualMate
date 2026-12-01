import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/ui/onboarding/viewmodels/ical_url_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Next stays disabled for a link that is not a calendar URL', () {
    final viewModel = IcalUrlViewModel(_UnusedScheduleSourceProvider());

    expect(viewModel.isValid, isFalse);

    viewModel.setUrl('not-a-calendar');
    expect(viewModel.isValid, isFalse);
    expect(viewModel.urlHasError, isTrue);

    viewModel.setUrl(' webcal://example.com/calendar.ics ');
    expect(viewModel.isValid, isTrue);
    expect(viewModel.urlHasError, isFalse);
    // The field keeps the raw input; only validation and saving trim it.
    expect(viewModel.url, ' webcal://example.com/calendar.ics ');
  });

  test('saving stores the trimmed link', () async {
    final sources = _UnusedScheduleSourceProvider();
    final viewModel = IcalUrlViewModel(sources)
      ..setUrl('  https://example.com/feed.ics ');

    await viewModel.save();

    expect(sources.savedIcalUrl, 'https://example.com/feed.ics');
  });
}

class _UnusedScheduleSourceProvider implements ScheduleSourceProvider {
  String? savedIcalUrl;

  @override
  Future<void> setupForIcal(String url) async => savedIcalUrl = url;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected call: $invocation');
}
