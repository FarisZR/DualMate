import 'dart:async';

import 'package:dualmate/canteen/business/canteen_location_service.dart';
import 'package:dualmate/common/application_constants.dart';
import 'package:dualmate/common/appstart/notification_settings_state.dart';
import 'package:dualmate/common/background/task_callback.dart';
import 'package:dualmate/common/background/void_background_work_scheduler.dart';
import 'package:dualmate/common/background/work_scheduler_service.dart';
import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/notification_api.dart';
import 'package:dualmate/common/ui/viewmodels/root_view_model.dart';
import 'package:dualmate/schedule/ui/notification/next_day_information_notification.dart';
import 'package:dualmate/ui/settings/settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiwi/kiwi.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:property_change_notifier/property_change_notifier.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../canteen/test_canteen_location_service.dart';

void main() {
  setUp(() {
    KiwiContainer().clear();
    final preferencesProvider = _FakePreferencesProvider();
    KiwiContainer().registerInstance<PreferencesProvider>(preferencesProvider);
    KiwiContainer().registerInstance<CanteenLocationService>(
      TestCanteenLocationService(),
    );
    KiwiContainer().registerInstance<WorkSchedulerService>(
      _AvailableWorkScheduler(),
    );
    KiwiContainer().registerInstance<TaskCallback>(
      _FakeTaskCallback(),
      name: NextDayInformationNotification.name,
    );
    KiwiContainer().registerInstance<NotificationApi>(VoidNotificationApi());
    KiwiContainer().registerInstance(
      NotificationSettingsState(
        initialStatus: NotificationSettingsStatus.ready,
      ),
    );
  });

  tearDown(() {
    KiwiContainer().clear();
  });

  testWidgets(
    'prettify schedule toggle can be changed before settings route disposes',
    (tester) async {
      final rootViewModel = RootViewModel(KiwiContainer().resolve());
      await rootViewModel.loadFromPreferences();

      await tester.pumpWidget(_wrapWithApp(rootViewModel, SettingsPage()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Improve schedule entries'));
      await tester.pump();

      await tester.pumpWidget(_wrapWithApp(rootViewModel, const SizedBox()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'notification controls stay visible while next-day task is unavailable',
    (tester) async {
      KiwiContainer().clear();
      final preferencesProvider = _FakePreferencesProvider();
      KiwiContainer().registerInstance<PreferencesProvider>(
        preferencesProvider,
      );
      KiwiContainer().registerInstance<CanteenLocationService>(
        TestCanteenLocationService(),
      );
      KiwiContainer().registerInstance<WorkSchedulerService>(
        VoidBackgroundWorkScheduler(),
      );
      KiwiContainer().registerInstance<NotificationApi>(VoidNotificationApi());
      final notificationState = NotificationSettingsState();
      notificationState.markUnavailable();
      KiwiContainer().registerInstance(notificationState);

      final rootViewModel = RootViewModel(KiwiContainer().resolve());
      await rootViewModel.loadFromPreferences();

      await tester.pumpWidget(_wrapWithApp(rootViewModel, SettingsPage()));
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Notifications'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();

      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('Notify in the evening'), findsOneWidget);
      expect(
        tester
            .widget<SwitchListTile>(
              find.widgetWithText(SwitchListTile, 'Notify in the evening'),
            )
            .onChanged,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'notification controls enable when deferred services become ready',
    (tester) async {
      KiwiContainer().clear();
      final preferencesProvider = _FakePreferencesProvider();
      final notificationState = NotificationSettingsState();
      KiwiContainer().registerInstance<PreferencesProvider>(
        preferencesProvider,
      );
      KiwiContainer().registerInstance<CanteenLocationService>(
        TestCanteenLocationService(),
      );
      KiwiContainer().registerInstance(notificationState);

      final rootViewModel = RootViewModel(KiwiContainer().resolve());
      await rootViewModel.loadFromPreferences();

      await tester.pumpWidget(_wrapWithApp(rootViewModel, SettingsPage()));
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Notifications'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();

      final loadingSwitch = tester.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, 'Notify in the evening'),
      );
      expect(loadingSwitch.onChanged, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      KiwiContainer().registerInstance<WorkSchedulerService>(
        _AvailableWorkScheduler(),
      );
      KiwiContainer().registerInstance<TaskCallback>(
        _FakeTaskCallback(),
        name: NextDayInformationNotification.name,
      );
      KiwiContainer().registerInstance<NotificationApi>(VoidNotificationApi());
      notificationState.markReady();
      await tester.pump();

      final readySwitch = tester.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, 'Notify in the evening'),
      );
      expect(readySwitch.onChanged, isNotNull);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('notification controls stay disabled when initialization fails', (
    tester,
  ) async {
    KiwiContainer().clear();
    final preferencesProvider = _FakePreferencesProvider();
    final notificationState = NotificationSettingsState();
    KiwiContainer().registerInstance<PreferencesProvider>(preferencesProvider);
    KiwiContainer().registerInstance<CanteenLocationService>(
      TestCanteenLocationService(),
    );
    KiwiContainer().registerInstance(notificationState);

    final rootViewModel = RootViewModel(KiwiContainer().resolve());
    await rootViewModel.loadFromPreferences();

    await tester.pumpWidget(_wrapWithApp(rootViewModel, SettingsPage()));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Notifications'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();

    notificationState.markFailed(StateError('notification init failed'));
    await tester.pump();

    expect(find.text('Notifications'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Notify in the evening'),
          )
          .onChanged,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('theme stays open for a pending write and can retry a failure', (
    tester,
  ) async {
    final preferences =
        KiwiContainer().resolve<PreferencesProvider>()
            as _FakePreferencesProvider;
    final pending = Completer<void>();
    preferences.themeWrite = pending.future;
    final root = RootViewModel(preferences);
    await tester.pumpWidget(_wrapWithApp(root, SettingsPage()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Color mode'));
    await tester.tap(find.text('Color mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, 'Light')).enabled,
      isFalse,
    );
    pending.completeError(StateError('write failed'));
    await tester.pumpAndSettle();
    expect(root.appTheme, AppTheme.System);
    expect(find.textContaining('Could not finish saving'), findsOneWidget);
    preferences.themeWrite = null;
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(root.appTheme, AppTheme.Light);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('settings groups expose the theme picker and current selection', (
    tester,
  ) async {
    final root = RootViewModel(KiwiContainer().resolve());
    await root.loadFromPreferences();
    await tester.pumpWidget(_wrapWithApp(root, SettingsPage()));
    await tester.pumpAndSettle();
    expect(find.byType(SliverAppBar), findsOneWidget);
    await tester.ensureVisible(find.text('Color mode'));
    await tester.tap(find.text('Color mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(root.appTheme, AppTheme.Dark);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Dark'), findsOneWidget);
  });

  testWidgets(
    'German settings and About scroll on a narrow phone with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 660);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final root = RootViewModel(KiwiContainer().resolve());
      await root.loadFromPreferences();
      await tester.pumpWidget(
        _wrapWithApp(root, SettingsPage(), locale: const Locale('de')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Farbmodus'), findsOneWidget);
      final about = find.text('Über DualMate');
      await tester.ensureVisible(about);
      await tester.pumpAndSettle();
      await tester.tap(about);
      await tester.pumpAndSettle();
      final policy = find.text('Datenschutzerklärung');
      await tester.ensureVisible(policy);
      await tester.pumpAndSettle();
      expect(policy.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('about sheet shows privacy policy link and View licenses', (
    tester,
  ) async {
    final rootViewModel = RootViewModel(KiwiContainer().resolve());
    await rootViewModel.loadFromPreferences();

    final launchedUrls = <Uri>[];
    final fakeLauncher = _RecordingUrlLauncherPlatform()..urls = launchedUrls;
    UrlLauncherPlatform.instance = fakeLauncher;

    await tester.pumpWidget(_wrapWithApp(rootViewModel, SettingsPage()));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('About this app'),
      200.0,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('About this app'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text(ApplicationVersion), findsOneWidget);
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.text('View licenses'), findsOneWidget);

    await tester.tap(find.text('Privacy policy'));
    await tester.pumpAndSettle();

    expect(launchedUrls, [Uri.parse(ApplicationPrivacyPolicyUrl)]);

    expect(tester.takeException(), isNull);
  });
}

Widget _wrapWithApp(
  RootViewModel rootViewModel,
  Widget child, {
  Locale? locale,
}) {
  return PropertyChangeProvider<RootViewModel, String>(
    value: rootViewModel,
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        LocalizationDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('de')],
      home: child,
    ),
  );
}

class _FakeTaskCallback implements TaskCallback {
  @override
  Future<void> cancel() async {}

  @override
  String getName() => 'fake-task';

  @override
  Future<void> run() async {}

  @override
  Future<void> schedule() async {}
}

class _AvailableWorkScheduler implements WorkSchedulerService {
  @override
  Future<void> cancelTask(String id) async {}

  @override
  Future<void> executeTask(String id) async {}

  @override
  bool isSchedulingAvailable() => true;

  @override
  void registerTask(TaskCallback task) {}

  @override
  Future<void> scheduleOneShotTaskAt(
    DateTime date,
    String id,
    String name,
  ) async {}

  @override
  Future<void> scheduleOneShotTaskIn(
    Duration delay,
    String id,
    String name,
  ) async {}

  @override
  Future<void> schedulePeriodic(
    Duration delay,
    String id, [
    bool needsNetwork = false,
  ]) async {}
}

class _FakePreferencesProvider implements PreferencesProvider {
  bool _prettifySchedule = false;
  final Map<String, Object?> _values = <String, Object?>{};

  @override
  Future<T?> get<T>(String key) async => _values[key] as T?;

  @override
  Future<void> set<T>(String key, T value) async {
    _values[key] = value;
  }

  @override
  Future<AppTheme> appTheme() async => AppTheme.System;

  Future<void>? themeWrite;

  @override
  Future<void> setAppTheme(AppTheme theme) async => await themeWrite;

  @override
  Future<bool> isFirstStart() async => false;

  @override
  Future<bool> getNotifyAboutNextDay() async => false;

  @override
  Future<bool> getNotifyAboutScheduleChanges() async => false;

  @override
  Future<bool> getPrettifySchedule() async => _prettifySchedule;

  @override
  Future<void> setPrettifySchedule(bool value) async {
    _prettifySchedule = value;
  }

  @override
  Future<bool> getUseDhMineForDates() async => false;

  @override
  Future<String?> getSelectedCanteenLocationId() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingUrlLauncherPlatform extends MockPlatformInterfaceMixin
    implements UrlLauncherPlatform {
  late List<Uri> urls;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<void> closeWebView() async {}

  @override
  Future<bool> launch(
    String url, {
    required bool useSafariVC,
    required bool useWebView,
    required bool enableJavaScript,
    required bool enableDomStorage,
    required bool universalLinksOnly,
    required Map<String, String> headers,
    String? webOnlyWindowName,
  }) async {
    urls.add(Uri.parse(url));
    return true;
  }

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    urls.add(Uri.parse(url));
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
