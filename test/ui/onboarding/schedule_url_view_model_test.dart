import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/ui/onboarding/viewmodels/schedule_url_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Next stays disabled for a link that is not a calendar URL', () {
    final viewModel = ScheduleUrlViewModel.ical(_RecordingScheduleSources());

    expect(viewModel.type, ScheduleSourceType.Ical);
    expect(viewModel.isValid, isFalse);

    viewModel.setUrl('not-a-calendar');
    expect(viewModel.isValid, isFalse);
    expect(viewModel.urlHasError, isTrue);

    viewModel.setUrl(' webcal://example.com/calendar.ics ');
    expect(viewModel.isValid, isTrue);
    expect(viewModel.urlHasError, isFalse);
    expect(viewModel.url, ' webcal://example.com/calendar.ics ');
  });

  test('saving an iCal step stores the trimmed link', () async {
    final sources = _RecordingScheduleSources();
    final viewModel = ScheduleUrlViewModel.ical(sources)
      ..setUrl('  https://example.com/feed.ics ');

    await viewModel.save();

    expect(sources.savedIcalUrl, 'https://example.com/feed.ics');
    expect(sources.savedRaplaUrl, isNull);
  });

  test('a Rapla step accepts only Rapla links', () {
    final viewModel = ScheduleUrlViewModel.rapla(_RecordingScheduleSources());

    expect(viewModel.type, ScheduleSourceType.Rapla);
    viewModel.setUrl('https://example.com/feed.ics');
    expect(viewModel.isValid, isFalse);
    expect(viewModel.urlHasError, isTrue);

    viewModel.setUrl('http://rapla.example.com/rapla?key=abc');
    expect(viewModel.isValid, isTrue);
    expect(viewModel.urlHasError, isFalse);
  });

  test('saving a Rapla step stores the link as entered', () async {
    final sources = _RecordingScheduleSources();
    final viewModel = ScheduleUrlViewModel.rapla(sources)
      ..setUrl('http://rapla.example.com/rapla?key=abc ');

    await viewModel.save();

    expect(sources.savedRaplaUrl, 'http://rapla.example.com/rapla?key=abc ');
    expect(sources.savedIcalUrl, isNull);
  });

  test('every URL change notifies listeners of the url and its error', () {
    final viewModel = ScheduleUrlViewModel.rapla(_RecordingScheduleSources());
    final changed = <String?>[];
    viewModel.addListener(() => changed.add('url'), ['url']);
    viewModel.addListener(() => changed.add('urlHasError'), ['urlHasError']);

    viewModel.setUrl('x');

    expect(changed, ['url', 'urlHasError']);
  });
}

class _RecordingScheduleSources implements ScheduleSourceProvider {
  String? savedIcalUrl;
  String? savedRaplaUrl;

  @override
  Future<void> setupForIcal(String url) async => savedIcalUrl = url;

  @override
  Future<void> setupForRapla(String url) async => savedRaplaUrl = url;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected call: $invocation');
}
