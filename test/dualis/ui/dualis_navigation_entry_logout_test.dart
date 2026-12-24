import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/dualis/model/module.dart';
import 'package:dualmate/dualis/model/semester.dart';
import 'package:dualmate/dualis/model/study_grades.dart';
import 'package:dualmate/dualis/service/dualis_service.dart';
import 'package:dualmate/dualis/ui/dualis_navigation_entry.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/ui/schedule_page.dart';
import 'package:dualmate/schedule/ui/viewmodels/schedule_view_model.dart';
import 'package:dualmate/schedule/ui/viewmodels/weekly_schedule_view_model.dart';
import 'package:dualmate/ui/navigation/section_visibility.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiwi/kiwi.dart';
import 'package:provider/provider.dart';

import '../../schedule/schedule_test_data.dart';
import '../../support/in_memory_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    KiwiContainer().clear();
    SchedulePage.resetSharedState();
  });

  tearDown(() {
    SchedulePage.resetSharedState();
    KiwiContainer().clear();
  });

  testWidgets(
    'Dualis logout logs out grades without disposing a mounted SchedulePage',
    (tester) async {
      final preferences = PreferencesProvider(
        InMemoryPreferencesAccess(),
        InMemorySecureStorageAccess(),
      );
      final dualisService = _FakeDualisService();
      final scheduleProvider = _FakeScheduleProvider();
      final sourceProvider = FakeScheduleSourceProvider(valid: true);

      KiwiContainer().registerInstance<PreferencesProvider>(preferences);
      KiwiContainer().registerInstance<DualisService>(dualisService);
      KiwiContainer().registerInstance<ScheduleProvider>(scheduleProvider);
      KiwiContainer().registerInstance<ScheduleSourceProvider>(sourceProvider);

      final dualisEntry = DualisNavigationEntry();
      final gradesViewModel = dualisEntry.viewModel();
      final scheduleViewModel = ScheduleViewModel(sourceProvider);
      addTearDown(gradesViewModel.dispose);
      addTearDown(scheduleViewModel.dispose);

      await gradesViewModel.login(Credentials('student', 'secret'));
      expect(gradesViewModel.loginState, LoginState.LoggedIn);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            LocalizationDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('de')],
          home: Builder(
            builder: (context) => Scaffold(
              appBar: AppBar(actions: dualisEntry.appBarActions(context)),
              body: ChangeNotifierProvider<ScheduleViewModel>.value(
                value: scheduleViewModel,
                child: SectionVisibility(active: false, child: SchedulePage()),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final scheduleChildElement = tester.element(
        find
            .descendant(
              of: find.byType(SchedulePage),
              matching: find.byType(Builder),
            )
            .first,
      );
      final weeklyViewModel = Provider.of<WeeklyScheduleViewModel>(
        scheduleChildElement,
        listen: false,
      );
      expect(weeklyViewModel.isDisposed, isFalse);

      // The schedule keeps loading, so the page itself never settles.
      Future<void> settleDialog() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await tester.tap(find.byIcon(Icons.logout_rounded));
      await settleDialog();
      expect(dualisService.logoutCalls, 0);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await settleDialog();
      expect(gradesViewModel.loginState, LoginState.LoggedIn);

      await tester.tap(find.byIcon(Icons.logout_rounded));
      await settleDialog();
      await tester.tap(find.text('Log out').last);
      await settleDialog();

      expect(dualisService.logoutCalls, 1);
      expect(gradesViewModel.loginState, LoginState.LoggedOut);
      expect(weeklyViewModel.isDisposed, isFalse);

      // Schedule view model remains usable after Dualis logout.
      expect(() => weeklyViewModel.setScheduleVisible(true), returnsNormally);
      await tester.pump();
    },
  );
}

class _FakeScheduleProvider with StubRenameScheduleProvider {
  @override
  Future<Schedule> getCachedSchedule(DateTime start, DateTime end) async =>
      Schedule();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected ScheduleProvider call: $invocation');
}

class _FakeDualisService extends DualisService {
  int logoutCalls = 0;

  @override
  Future<LoginResult> login(
    String username,
    String password, [
    CancellationToken? cancellationToken,
  ]) async => LoginResult.LoggedIn;

  @override
  Future<StudyGrades> queryStudyGrades([
    CancellationToken? cancellationToken,
  ]) async => StudyGrades(1.7, 120, 0, 0);

  @override
  Future<List<String>> querySemesterNames([
    CancellationToken? cancellationToken,
  ]) async => const [];

  @override
  Future<List<Module>> queryAllModules([
    CancellationToken? cancellationToken,
  ]) async => const [];

  @override
  Future<Semester> querySemester(
    String name, [
    CancellationToken? cancellationToken,
  ]) async => Semester(name, const []);

  @override
  Future<void> logout([CancellationToken? cancellationToken]) async {
    logoutCalls++;
  }

  @override
  void clearCache() {}
}
