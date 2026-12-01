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
    expect(viewModel.url, 'webcal://example.com/calendar.ics');
  });
}

class _UnusedScheduleSourceProvider implements ScheduleSourceProvider {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected call: $invocation');
}
