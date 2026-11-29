import 'package:dualmate/canteen/business/canteen_location_service.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/dualis/service/dualis_service.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/ui/onboarding/viewmodels/onboarding_view_model.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/ui/onboarding/viewmodels/dualis_login_view_model.dart';
import 'package:dualmate/ui/onboarding/viewmodels/rapla_url_view_model.dart';
import 'package:dualmate/ui/onboarding/viewmodels/select_source_view_model.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiwi/kiwi.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../canteen/test_canteen_location_service.dart';
import '../../schedule/schedule_test_data.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    KiwiContainer().clear();

    // Secure storage uses a platform channel; stub it so DualisLoginViewModel
    // .save() does not throw during finishOnboarding().
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async => null,
        );
  });

  tearDown(() {
    KiwiContainer().clear();
  });

  const raplaUrl = 'https://rapla.dhbw.de/rapla?key=onboarding';
  for (final choice in [
    ScheduleSourceType.Rapla,
    ScheduleSourceType.Dualis,
    ScheduleSourceType.None,
  ]) {
    test(
      'finishing onboarding with ${choice.name} replaces the timetable',
      () async {
        final secrets = <String, String?>{};
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel(
                'plugins.it_nomads.com/flutter_secure_storage',
              ),
              (call) async {
                final key = call.arguments['key'] as String?;
                switch (call.method) {
                  case 'write':
                    secrets[key!] = call.arguments['value'] as String?;
                  case 'read':
                    return secrets[key];
                  case 'delete':
                    secrets.remove(key);
                }
                return null;
              },
            );
        final stack = await ScheduleTestStack.open(_NoSchedule());
        final container = KiwiContainer();
        container.registerInstance<PreferencesProvider>(stack.preferences);
        container.registerInstance<CanteenLocationService>(
          TestCanteenLocationService(),
        );
        container.registerInstance<ScheduleSourceProvider>(stack.sources);
        container.registerInstance<DualisService>(_FakeDualisService());
        final viewModel = OnboardingViewModel(
          stack.preferences,
          stack.sources,
          () {},
        );

        (viewModel.pages['selectSource']!.viewModel() as SelectSourceViewModel)
            .setScheduleSourceType(choice);
        await viewModel.nextPage();
        if (choice == ScheduleSourceType.Rapla) {
          (viewModel.pages['rapla']!.viewModel() as RaplaUrlViewModel)
              .setRaplaUrl(raplaUrl);
          await viewModel.nextPage();
        }
        expect(viewModel.currentStep, 'dualis');
        final dualis =
            viewModel.pages['dualis']!.viewModel() as DualisLoginViewModel;
        dualis
          ..username = 'student@dhbw.example'
          ..password = 'secret';
        await viewModel.nextPage(); // dualis -> canteenLocation
        viewModel.pages['canteenLocation']!.viewModel().setIsValid(true);
        await viewModel.nextPage();

        final configured = await stack.timetables.load();
        expect(
          configured.map((source) => source.type),
          choice == ScheduleSourceType.None ? isEmpty : [choice],
        );
        if (choice == ScheduleSourceType.Rapla) {
          expect(configured.single.value, raplaUrl);
        }
        expect(stack.sources.currentScheduleSourceType, choice);
      },
    );
  }
}

class _NoSchedule implements ScheduleSource {
  @override
  bool canQuery() => true;

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? cancellationToken,
  ]) async => ScheduleQueryResult(Schedule(), const []);
}

class _FakeDualisService implements DualisService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
