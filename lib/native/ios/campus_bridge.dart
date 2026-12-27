import 'dart:async';
import 'dart:convert';

import 'package:dualmate/canteen/background/background_canteen_update.dart';
import 'package:dualmate/canteen/business/canteen_location_service.dart';
import 'package:dualmate/canteen/business/canteen_provider.dart';
import 'package:dualmate/canteen/model/canteen_filter.dart';
import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/canteen/ui/viewmodels/canteen_view_model.dart';
import 'package:dualmate/common/appstart/app_initializer.dart';
import 'package:dualmate/common/appstart/locale_preference_sync.dart';
import 'package:dualmate/common/appstart/performance_fixture_mode.dart';
import 'package:dualmate/common/background/background_work_scheduler.dart';
import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/logging/sentry_configuration.dart';
import 'package:dualmate/common/ui/notification_api.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/common/util/widget_navigation_payload.dart';
import 'package:dualmate/date_management/ui/viewmodels/date_management_view_model.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:dualmate/native/widget/widget_helper.dart';
import 'package:dualmate/schedule/background/background_schedule_update.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/reminders/class_reminder.dart';
import 'package:dualmate/schedule/reminders/class_reminder_controller.dart';
import 'package:dualmate/ui/onboarding/viewmodels/dualis_login_view_model.dart';
import 'package:dualmate/ui/onboarding/viewmodels/schedule_url_view_model.dart';
import 'package:dualmate/schedule/ui/viewmodels/weekly_schedule_view_model.dart';
import 'package:flutter/services.dart';
import 'package:kiwi/kiwi.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'campus_snapshots.dart';
import 'evening_preview.dart';
import 'timetable_editor.dart';

const _channel = MethodChannel('com.fariszr.dualmate/campus');

Future<void> startCampusBridge({
  Future<void> Function()? prepareFixtures,
}) async {
  if (isSentryRuntimeEnabled()) {
    // A reporting outage must not prevent the native scene from starting.
    unawaited(SentryFlutter.init(configureSentryOptions).catchError((_) {}));
  }
  await initializeAppBase(false);
  final c = KiwiContainer();
  final sources = c.resolve<ScheduleSourceProvider>();
  if (!isPerformanceFixtureMode) await sources.setupScheduleSource();
  await prepareFixtures?.call();
  await initializeAppBackground(
    false,
    createWorkScheduler: createWorkScheduler,
  );
  final session = CampusSession(
    c,
    (topic, data) => _channel.invokeMethod<void>(topic, jsonEncode(data)),
  );
  _channel.setMethodCallHandler((call) async {
    try {
      await session.handle(
        call.method,
        Map<String, dynamic>.from(call.arguments as Map),
      );
    } on PlatformException {
      rethrow;
    } catch (_) {
      // Do not surface exception text (which can include credentials or URLs).
      throw PlatformException(code: 'unavailable');
    }
  });
  await session.start();
}

typedef Publish = Future<void> Function(String topic, Snapshot data);

/// The engine owns a single set of Dart view models for the life of the scene.
/// Publish changes as they happen, including cached data before a refresh ends.
class CampusSession {
  final KiwiContainer c;
  final Publish publish;
  CampusSession(this.c, this.publish);
  late final preferences = c.resolve<PreferencesProvider>();
  late final locations = c.resolve<CanteenLocationService>();
  late final sources = c.resolve<ScheduleSourceProvider>();
  late final schedule = c.resolve<ScheduleProvider>();
  late final reminders = c.resolve<ClassReminderController>();
  late final week = WeeklyScheduleViewModel(schedule, sources);
  late final menu = CanteenViewModel(c.resolve(), locations);
  late final dates = DateManagementViewModel(
    c.resolve(),
    preferences,
    c.resolve(),
    sources,
  );
  late final grades = StudyGradesViewModel(preferences, c.resolve(), sources);
  late final editor = TimetableEditor(c);
  DateTime _menuWeek = toStartOfWeek(DateTime.now());
  Future<void>? _menuReady;
  Future<void>? _weekReady;
  bool? _wasActive;
  final _pending = <String>{};

  // One transition can change several properties synchronously.
  void _emit(String topic, Snapshot Function() read) {
    if (!_pending.add(topic)) return;
    scheduleMicrotask(() {
      _pending.remove(topic);
      unawaited(publish(topic, read()));
    });
  }

  Future<void> start() async {
    // Android defaults both preferences to true. A class reminder should not
    // implicitly opt a student into either type of summary on iOS.
    if (await preferences.get<bool>(
          PreferencesProvider.NotifyAboutScheduleChanges,
        ) ==
        null) {
      await preferences.setNotifyAboutScheduleChanges(false);
    }
    if (await preferences.get<bool>(PreferencesProvider.NotifyAboutNextDay) ==
        null) {
      await preferences.setNotifyAboutNextDay(false);
    }
    await LocalePreferenceSync(preferencesProvider: preferences).syncNow();
    week.addListener(_sendWeek);
    reminders.addListener(_sendWeek);
    menu.addListener(_sendMenu);
    dates.addListener(() => _emit('dates', () => datesSnapshot(dates)));
    grades.addListener(() => _emit('grades', () => gradesSnapshot(grades)));
    c.resolve<WidgetHelper>().publishSnapshot = updateWidgets;
    WidgetNavigationPayloadStore.instance.addListener(_openNotification);
    await _settings();
    _openNotification();
    unawaited(c.resolve<WidgetHelper>().requestWidgetRefresh());
  }

  void _openNotification() {
    final payload = WidgetNavigationPayloadStore.instance.takeSchedulePayload();
    final day = payload?.dayStart ?? payload?.start;
    if (day != null)
      unawaited(publish('openDay', {'day': day.millisecondsSinceEpoch}));
  }

  Future<void> handle(String method, Map<String, dynamic> args) async {
    switch (method) {
      case 'week':
      case 'refreshWeek':
      case 'hide':
      case 'reminder':
      case 'rename':
        await _scheduleAction(method, args);
      case 'menu':
      case 'refreshMenu':
        await _menuAction(method, args);
      case 'grades':
      case 'login':
      case 'logout':
      case 'semester':
        await _gradesAction(method, args);
      case 'dates':
        await _datesAction(args);
      case 'edit':
        await publish('editor', await editor.edit(args));
        if (args['action'] == 'save') await _settings();
      case 'settings':
        await _settingsAction(args);
      case 'setup':
        await _setup(args);
      case 'activity':
        await _activity(args);
      case 'background':
        final success = await runRegisteredRefreshes([
          BackgroundScheduleUpdate.name,
          BackgroundCanteenUpdate.name,
        ]);
        if (!success) throw PlatformException(code: 'unavailable');
      default:
        throw MissingPluginException();
    }
  }

  Future<void> _activity(Map<String, dynamic> args) async {
    final active = args['active'] as bool;
    week.setAppInForeground(active);
    week.setScheduleVisible(args['schedule'] as bool);
    if (_wasActive == active) return;
    _wasActive = active;
    await preferences.setIsAppAttended(active);
    if (active) {
      await reminders.onAppResumed();
      _openNotification();
    }
  }

  Future<void> _settings() async {
    final current = await locations.getSelectedLocation();
    await publish('settings', {
      'onboarding': await preferences.isFirstStart(),
      'configured': sources.didSetupCorrectly(),
      'location': current.id,
      'locations': [
        for (final item in CanteenLocations.supported)
          {'id': item.id, 'name': item.name, 'subtitle': item.subtitle},
      ],
      'theme': (await preferences.appTheme()).name,
      'prettify': await preferences.getPrettifySchedule(),
      'dhMine': await preferences.getUseDhMineForDates(),
      'notify': await preferences.getNotifyAboutScheduleChanges(),
      'summary': await preferences.getNotifyAboutNextDay(),
    });
  }

  Future<void> _settingsAction(Map<String, dynamic> args) async {
    if (args['location'] case String id)
      await locations.setSelectedLocation(
        CanteenLocations.supportedFromId(id)!,
      );
    if (args['theme'] case String theme)
      await preferences.setAppTheme(AppTheme.values.byName(theme));
    if (args['dhMine'] case bool value)
      await preferences.setUseDhMineForDates(value);
    if (args['prettify'] case bool value) {
      await preferences.setPrettifySchedule(value);
      if (_weekReady != null) await week.refreshVisibleWeek();
    }
    if (args['notify'] == true || args['summary'] == true) await _authorize();
    if (args['notify'] case bool value)
      await preferences.setNotifyAboutScheduleChanges(value);
    if (args['summary'] case bool value)
      await preferences.setNotifyAboutNextDay(value);
    await _settings();
    if (args.containsKey('summary')) await _updatePreviews();
  }

  Future<void> _authorize() async {
    final api = c.resolve<NotificationApi>();
    if (!await api.areNotificationsEnabled() &&
        await api.requestRuntimePermission() != true) {
      throw PlatformException(code: 'permission');
    }
  }

  Future<void> _setup(Map<String, dynamic> args) async {
    final type = ScheduleSourceType.values.byName(args['type']);
    switch (type) {
      case ScheduleSourceType.Dualis:
        final login = DualisLoginViewModel(preferences, c.resolve());
        try {
          await login.testCredentials(args['username'], args['password']);
          if (!login.loginSuccess) throw PlatformException(code: 'login');
          await login.save();
          await sources.setupForDualis();
        } finally {
          login.dispose();
        }
      case ScheduleSourceType.Rapla || ScheduleSourceType.Ical:
        final url = type == ScheduleSourceType.Rapla
            ? ScheduleUrlViewModel.rapla(sources)
            : ScheduleUrlViewModel.ical(sources);
        try {
          url.setUrl((args['url'] as String).trim());
          if (!url.isValid) throw PlatformException(code: 'url');
          await url.save();
        } finally {
          url.dispose();
        }
      case ScheduleSourceType.None:
        if (sources.timetables.isNotEmpty)
          throw StateError('Already configured');
        await sources.setupWithoutSchedule();
    }
    await locations.setSelectedLocation(
      CanteenLocations.supportedFromId(args['location'])!,
    );
    await preferences.setIsFirstStart(false);
    await _settings();
  }

  List<ScheduleEntry> get _entries =>
      week.getCachedWeek(week.currentDateStart, week.currentDateEnd)?.entries ??
      const [];
  void _sendWeek() => _emit(
    'week',
    () => {
      'start': week.currentDateStart.millisecondsSinceEpoch,
      'days': week.clippedDateEnd?.weekday ?? DateTime.friday,
      'startHour': week.displayStartHour,
      'endHour': week.displayEndHour,
      'loading': week.isUpdating,
      'failed':
          week.visibleWeekMayMissClasses ||
          week.visibleWeekLoadFailed ||
          week.initializeFailed,
      'paused': reminders.remindersPaused,
      'events': calendarEvents(_entries, reminders.ruleFor),
      'renames': [
        for (final r in week.pendingRenames)
          {'source': r.sourceIdentity, 'old': r.oldTitle, 'new': r.newTitle},
      ],
      'nearby': [
        _nearbyWeek(toPreviousWeek(week.currentDateStart)),
        _nearbyWeek(toNextWeek(week.currentDateStart)),
      ].nonNulls.toList(),
    },
  );

  /// The neighbours are drawn while a swipe is under way. They only hold what
  /// is cached, so an empty one counts as loading until the student opens it.
  Snapshot? _nearbyWeek(DateTime start) {
    final schedule = week.getCachedWeek(start, toNextWeek(start));
    if (schedule == null) return null;
    final hours = WeeklyScheduleViewModel.resolveDisplayHours(schedule);
    return {
      'start': start.millisecondsSinceEpoch,
      'days': WeeklyScheduleViewModel.resolveWeeklyDisplayRange(
        start,
        schedule,
      ).end.weekday,
      'startHour': hours.start,
      'endHour': hours.end,
      'loading': schedule.entries.isEmpty,
      'failed': false,
      'paused': reminders.remindersPaused,
      'events': calendarEvents(schedule.entries, reminders.ruleFor),
      'renames': const <Snapshot>[],
    };
  }

  Future<void> _scheduleAction(String method, Map<String, dynamic> args) async {
    await (_weekReady ??= week.initialize());
    switch (method) {
      case 'week':
        final day = DateTime.fromMillisecondsSinceEpoch(args['day']);
        await week.openWeekContaining(day);
      case 'refreshWeek':
        await week.refreshVisibleWeek();
      case 'hide':
        final entry = _entries.firstWhere(
          (e) => occurrenceKey(e) == args['id'],
        );
        if (await sources.setModuleIncluded(entry, false)) {
          await reminders.reconcileAfterSourceChange(
            removeFor: args['removeReminder'] == true ? entry : null,
          );
          await c.resolve<WidgetHelper>().requestWidgetRefresh();
        }
      case 'reminder':
        await _setReminder(args);
      case 'rename':
        final rename = week.pendingRenames.firstWhere(
          (r) => r.key == (args['source'], args['old'], args['new']),
        );
        if (args['keep'] == true) {
          await schedule.acceptPendingRename(rename);
        } else {
          await schedule.dismissPendingRename(rename);
        }
    }
    await week.prefetchAdjacentWeeks(week.currentDateStart);
    _sendWeek();
  }

  Future<void> _setReminder(Map<String, dynamic> args) async {
    final entry = _entries.firstWhere((e) => occurrenceKey(e) == args['id']);
    final minutes = args['minutes'] as int;
    if (minutes == 0) {
      await reminders.removeReminder(entry);
    } else {
      await _authorize();
      final result = await reminders.saveReminder(
        entry: entry,
        offset: Duration(minutes: minutes),
        scope: args['recurring'] == true
            ? ClassReminderScope.recurring
            : ClassReminderScope.oneTime,
      );
      if (result != ReminderActivationResult.active)
        throw PlatformException(
          code: result == ReminderActivationResult.permissionsRequired
              ? 'permission'
              : 'past',
        );
    }
  }

  void _sendMenu() => _emit(
    'menu',
    () => {
      ..._menuSnapshot(_menuWeek),
      'suggested': menu
          .nearestVisibleContentDay(
            menu.today,
            precomputedDays: menu.contentDaysForWeek(_menuWeek),
          )
          ?.millisecondsSinceEpoch,
      // Swiping past Friday shows Monday’s meals. A week without any counts
      // as loading until the student opens it.
      'nearby': [
        for (final start in [addDays(_menuWeek, -7), addDays(_menuWeek, 7)])
          if (menu.hasWeekData(start))
            {
              ..._menuSnapshot(start),
              'loading': menu.contentDaysForWeek(start).isEmpty,
              'failed': false,
            },
      ],
    },
  );

  Snapshot _menuSnapshot(DateTime start) => {
    'start': start.millisecondsSinceEpoch,
    'location': menu.selectedLocation.id,
    'loading': menu.isLoadingWeek(start),
    'failed': menu.failedToLoadWeek(start),
    'filter': menu.filter.name,
    'meals': [
      for (final day in menu.contentDaysForWeek(start))
        for (final meal in menu.mealsForDay(start, day)) mealSnapshot(meal),
    ],
  };

  Future<void> _prepareMenu() async {
    await menu.prepareForNavigation();
    menu.initialize();
  }

  Future<void> _menuAction(String method, Map<String, dynamic> args) async {
    await (_menuReady ??= _prepareMenu());
    _menuWeek = toStartOfWeek(DateTime.fromMillisecondsSinceEpoch(args['day']));
    if (args['filter'] case String filter)
      menu.setFilter(CanteenFilter.values.byName(filter));
    await menu.loadWeek(
      _menuWeek,
      forceRefresh: method == 'refreshMenu',
      allowNetworkRefresh: !isPerformanceFixtureMode,
    );
    menu.prefetchAdjacentWeeks(_menuWeek);
    _sendMenu();
  }

  Future<void> _datesAction(Map<String, dynamic> args) async {
    await dates.prepare();
    if (args['more'] == true) {
      await dates.loadNextRaplaPage(bypassCooldown: true);
    } else {
      if (args['database'] case String id)
        dates.setCurrentDateDatabase(
          dates.allDateDatabases.firstWhere((db) => db.id == id),
        );
      if (args['year'] case String year) dates.setCurrentSelectedYear(year);
      if (args['past'] case bool value) {
        dates.setShowPassedDates(value);
        return;
      }
      if (args['future'] case bool value) {
        dates.setShowFutureDates(value);
        return;
      }
      await dates.updateDates();
    }
    _emit('dates', () => datesSnapshot(dates));
  }

  Future<void> _gradesAction(String method, Map<String, dynamic> args) async {
    switch (method) {
      case 'grades':
        if (args['force'] == true) {
          await grades.refreshData(force: true);
        } else {
          await grades.onPageVisible();
        }
      case 'semester':
        await grades.selectSemester(args['name']);
      case 'login':
        final credentials = Credentials(args['username'], args['password']);
        if (!await grades.login(credentials))
          throw PlatformException(code: 'login');
        if (args['remember'] == true) await grades.saveCredentials(credentials);
      case 'logout':
        await grades.logout();
        await grades.clearCredentials();
    }
    _emit('grades', () => gradesSnapshot(grades));
  }

  int _widgetRevision = 0;
  late final previews = EveningPreview(c.resolve(), preferences);

  Future<void> updateWidgets() async {
    final revision = ++_widgetRevision;
    final start = toStartOfDay(DateTime.now());
    final entries = (await schedule.getCachedSchedule(
      start,
      addDays(start, 14),
    )).entries;
    final provider = c.resolve<CanteenProvider>();
    final menus = await Future.wait([
      for (var i = 0; i < 3; i++) provider.getCachedWeek(addDays(start, i * 7)),
    ]);
    if (revision != _widgetRevision) return;
    final end = addDays(start, 14);
    final meals = menus
        .expand((week) => week)
        .where((day) => !day.date.isBefore(start) && day.date.isBefore(end))
        .expand((day) => day.meals);
    await publish(
      'widgets',
      widgetSnapshot(entries, meals, start: start, end: end),
    );
    if (await preferences.getNotifyAboutNextDay()) await previews.sync(entries);
  }

  Future<void> _updatePreviews() async {
    final day = toStartOfDay(DateTime.now());
    final entries = await schedule.getCachedSchedule(day, addDays(day, 9));
    await previews.sync(entries.entries);
  }
}
