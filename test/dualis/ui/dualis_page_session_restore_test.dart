import 'dart:async';

import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/expressive_loading_indicator.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/dualis/model/module.dart';
import 'package:dualmate/dualis/model/semester.dart';
import 'package:dualmate/dualis/model/study_grades.dart';
import 'package:dualmate/dualis/service/dualis_service.dart';
import 'package:dualmate/dualis/ui/dualis_page.dart';
import 'package:dualmate/dualis/ui/login/dualis_login_page.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:dualmate/dualis/ui/widgets/login_form_widget.dart';
import 'package:dualmate/ui/navigation/section_visibility.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../schedule/schedule_test_data.dart';

import 'package:kiwi/kiwi.dart';
import 'package:provider/provider.dart';

import '../../support/in_memory_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    KiwiContainer().clear();
  });

  tearDown(() {
    KiwiContainer().clear();
  });

  testWidgets('does not show login page before restoring saved session', (
    tester,
  ) async {
    final preferences = PreferencesProvider(
      InMemoryPreferencesAccess(),
      InMemorySecureStorageAccess(),
    );
    KiwiContainer().registerInstance<PreferencesProvider>(preferences);
    await preferences.storeDualisCredentials(
      Credentials('saved-user', 'saved-pass'),
    );

    final dualisService = _DelayedLoginDualisService();
    final viewModel = StudyGradesViewModel(
      preferences,
      dualisService,
      ScheduleSourceProvider(preferences, true, TestTimetables()),
    );
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_wrapWithApp(viewModel));
    await tester.pump();

    expect(find.byType(DualisLoginPage), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('dualis_restoring_page')),
      findsOneWidget,
    );
    expect(find.byType(ExpressiveLoadingIndicator), findsOneWidget);

    dualisService.completeLogin();
    await tester.pumpAndSettle();

    expect(find.byType(DualisLoginPage), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('dualis_logged_in_pager')),
      findsOneWidget,
    );
  });

  testWidgets('activates only while its section is visible', (tester) async {
    final preferences = PreferencesProvider(
      InMemoryPreferencesAccess(),
      InMemorySecureStorageAccess(),
    );
    KiwiContainer().registerInstance<PreferencesProvider>(preferences);
    final viewModel = _CountingStudyGradesViewModel(
      preferences,
      _DelayedLoginDualisService(),
      ScheduleSourceProvider(preferences, true, TestTimetables()),
    );
    addTearDown(viewModel.dispose);
    final visible = ValueNotifier<bool>(false);
    addTearDown(visible.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<StudyGradesViewModel>.value(
        value: viewModel,
        child: MaterialApp(
          localizationsDelegates: const [
            LocalizationDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('de')],
          home: ValueListenableBuilder<bool>(
            valueListenable: visible,
            child: const Scaffold(body: DualisPage()),
            builder: (_, active, page) =>
                SectionVisibility(active: active, child: page!),
          ),
        ),
      ),
    );
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(viewModel.visibleCalls, 0);

    visible.value = true;
    await tester.pump();
    await tester.pump();
    expect(viewModel.visibleCalls, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(viewModel.visibleCalls, 2);

    visible.value = false;
    await tester.pump();
    visible.value = true;
    await tester.pump();
    await tester.pump();
    expect(viewModel.visibleCalls, 3);
  });

  testWidgets('login form stays centered on wide screens after loading fades', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1280);

    final preferences = PreferencesProvider(
      InMemoryPreferencesAccess(),
      InMemorySecureStorageAccess(),
    );
    KiwiContainer().registerInstance<PreferencesProvider>(preferences);
    final viewModel = StudyGradesViewModel(
      preferences,
      _DelayedLoginDualisService(),
      ScheduleSourceProvider(preferences, true, TestTimetables()),
    );
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_wrapWithApp(viewModel));
    await tester.pumpAndSettle();

    expect(find.byType(DualisLoginPage), findsOneWidget);
    final formRect = tester.getRect(find.byType(LoginForm));
    expect(formRect.center.dx, closeTo(400.0, 1.0));
  });
}

Widget _wrapWithApp(StudyGradesViewModel viewModel) {
  return ChangeNotifierProvider<StudyGradesViewModel>.value(
    value: viewModel,
    child: MaterialApp(
      localizationsDelegates: const [
        LocalizationDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('de')],
      home: const Scaffold(body: DualisPage()),
    ),
  );
}

class _CountingStudyGradesViewModel extends StudyGradesViewModel {
  _CountingStudyGradesViewModel(super.a, super.b, super.c);
  int visibleCalls = 0;

  @override
  Future<void> onPageVisible() async => visibleCalls++;
}

class _DelayedLoginDualisService extends DualisService {
  final Completer<void> _loginCompleter = Completer<void>();

  @override
  Future<LoginResult> login(
    String username,
    String password, [
    CancellationToken? cancellationToken,
  ]) async {
    await _loginCompleter.future;
    return LoginResult.LoggedIn;
  }

  @override
  Future<List<Module>> queryAllModules([
    CancellationToken? cancellationToken,
  ]) async {
    return const <Module>[];
  }

  @override
  Future<Semester> querySemester(
    String name, [
    CancellationToken? cancellationToken,
  ]) async {
    return Semester(name, const <Module>[]);
  }

  @override
  Future<List<String>> querySemesterNames([
    CancellationToken? cancellationToken,
  ]) async {
    return const <String>[];
  }

  @override
  Future<StudyGrades> queryStudyGrades([
    CancellationToken? cancellationToken,
  ]) async {
    return StudyGrades(0, 0, 0, 0);
  }

  @override
  Future<void> logout([CancellationToken? cancellationToken]) async {}

  @override
  void clearCache() {}

  void completeLogin() {
    if (_loginCompleter.isCompleted) {
      return;
    }
    _loginCompleter.complete();
  }
}
