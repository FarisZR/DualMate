import 'dart:async';

import 'package:device_calendar/device_calendar.dart';
import 'package:dualmate/common/application_constants.dart';
import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/features/local_calendar_feature.dart';
import 'package:dualmate/common/data/preferences/preferences_access.dart';
import 'package:dualmate/common/data/preferences/secure_storage_access.dart';
import 'package:dualmate/date_management/data/calendar_access.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart'
    as schedule_sources;

class PreferencesProvider {
  static const String AppThemeKey = "AppTheme";
  static const String RaplaUrlKey = "RaplaUrl";
  static const String IsFirstStartKey = "IsFirstStart";
  static const String LastUsedLanguageCode = "LastUsedLanguageCode";
  static const String NotifyAboutNextDay = "NotifyAboutNextDay";
  static const String NotifyAboutScheduleChanges = "NotifyAboutScheduleChanges";
  static const String RateInStoreLaunchCountdown = "RateInStoreLaunchCountdown";
  static const String DontShowRateNowDialog = "RateNeverButtonPressed";
  static const String ExactAlarmPromptDeferredUntil =
      "ExactAlarmPromptDeferredUntil";
  static const String DualisStoreCredentials = "StoreDualisCredentials";
  static const String DualisUsername = "DualisUsername";
  static const String DualisPassword = "DualisPassword";
  static const String DualisLastRefreshAt = "DualisLastRefreshAt";
  static const String LastViewedSemester = "LastViewedSemester";
  static const String LastViewedDateEntryDatabase =
      "LastViewedDateEntryDatabase";
  static const String LastViewedDateEntryYear = "LastViewedDateEntryYear";
  static const String ScheduleSourceType = "ScheduleSourceType";
  static const String ScheduleIcalUrl = "ScheduleIcalUrl";
  static const String PrettifySchedule = "PrettifySchedule";
  static const String DidShowWidgetHelpDialog = "DidShowWidgetHelpDialog";
  static const String SynchronizeScheduleWithCalendar =
      "SynchronizeScheduleWithCalendar";
  static const String UseDhMineForDates = "UseDhMineForDates";
  static const String SelectedCanteenLocationId = "SelectedCanteenLocationId";
  static const String CachedCanteenLocationId = "CachedCanteenLocationId";
  static const String RaplaImportantEventsCache = "RaplaImportantEventsCache";
  static const String RaplaImportantEventsWindowEnd =
      "RaplaImportantEventsWindowEnd";
  static const String IsAppAttendedAt = "IsAppAttendedAt";
  static const Duration _appAttendedStaleness = Duration(minutes: 5);

  final PreferencesAccess _preferencesAccess;
  final SecureStorageAccess _secureStorageAccess;

  PreferencesProvider(this._preferencesAccess, this._secureStorageAccess);

  String _appThemeName(AppTheme theme) {
    return theme.toString().split('.').last;
  }

  Future<AppTheme> appTheme() async {
    var theme = await _preferencesAccess.get<String>(AppThemeKey);

    if (theme == null) {
      return AppTheme.System;
    }

    return AppTheme.values.firstWhere(
      (element) => _appThemeName(element) == theme,
      orElse: () {
        return AppTheme.System;
      },
    );
  }

  Future<void> setAppTheme(AppTheme value) async {
    await _preferencesAccess.set<String>(AppThemeKey, _appThemeName(value));
  }

  Future<void> setIsCalendarSyncEnabled(bool value) async {
    await _preferencesAccess.set<bool>(
      'isCalendarSyncEnabled',
      isLocalCalendarFeatureEnabled && value,
    );
  }

  Future<bool> isCalendarSyncEnabled() async {
    if (!isLocalCalendarFeatureEnabled) return false;

    return await _preferencesAccess.get<bool>('isCalendarSyncEnabled') ?? false;
  }

  Future<void> setSelectedCalendar(Calendar? selectedCalendar) async {
    if (!isLocalCalendarFeatureEnabled) {
      await _preferencesAccess.set<String>('SelectedCalendarId', '');
      return;
    }

    String? selectedCalendarId = selectedCalendar?.id;
    await _preferencesAccess.set<String>(
      'SelectedCalendarId',
      selectedCalendarId ?? '',
    );
  }

  Future<Calendar?> getSelectedCalendar() async {
    if (!isLocalCalendarFeatureEnabled) return null;

    Calendar? selectedCalendar;
    String? selectedCalendarId = await _preferencesAccess.get<String>(
      'SelectedCalendarId',
    );
    List<Calendar> availableCalendars = await CalendarAccess()
        .queryWriteableCalendars();
    availableCalendars.forEach((cal) {
      if (cal.id == selectedCalendarId) {
        selectedCalendar = cal;
      }
    });
    return selectedCalendar;
  }

  Future<String> getRaplaUrl() async {
    return await _preferencesAccess.get<String>(RaplaUrlKey) ?? "";
  }

  Future<bool> isFirstStart() async {
    return await _preferencesAccess.get<bool>(IsFirstStartKey) ?? true;
  }

  Future<void> setIsFirstStart(bool isFirstStart) async {
    await _preferencesAccess.set<bool>(IsFirstStartKey, isFirstStart);
  }

  Future<String?> getLastUsedLanguageCode() async {
    return await _preferencesAccess.get<String>(LastUsedLanguageCode);
  }

  Future<void> setLastUsedLanguageCode(String languageCode) async {
    await _preferencesAccess.set<String>(LastUsedLanguageCode, languageCode);
  }

  Future<bool> getNotifyAboutNextDay() async {
    return await _preferencesAccess.get<bool>(NotifyAboutNextDay) ?? true;
  }

  Future<void> setNotifyAboutNextDay(bool value) async {
    await _preferencesAccess.set<bool>(NotifyAboutNextDay, value);
  }

  Future<bool> getNotifyAboutScheduleChanges() async {
    return await _preferencesAccess.get<bool>(NotifyAboutScheduleChanges) ??
        true;
  }

  Future<void> setNotifyAboutScheduleChanges(bool value) async {
    await _preferencesAccess.set<bool>(NotifyAboutScheduleChanges, value);
  }

  Future<bool> getDontShowRateNowDialog() async {
    return await _preferencesAccess.get<bool>(DontShowRateNowDialog) ?? false;
  }

  Future<void> setDontShowRateNowDialog(bool value) async {
    await _preferencesAccess.set<bool>(DontShowRateNowDialog, value);
  }

  Future<DateTime?> getExactAlarmPromptDeferredUntil() async {
    final millis = await _preferencesAccess.get<int>(
      ExactAlarmPromptDeferredUntil,
    );
    return millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis);
  }

  Future<void> setExactAlarmPromptDeferredUntil(DateTime until) async {
    await _preferencesAccess.set<int>(
      ExactAlarmPromptDeferredUntil,
      until.millisecondsSinceEpoch,
    );
  }

  Future<void> storeDualisCredentials(Credentials credentials) async {
    await _secureStorageAccess.set(DualisUsername, credentials.username);
    await _secureStorageAccess.set(DualisPassword, credentials.password);
  }

  Future<Credentials> loadDualisCredentials() async {
    var username = await _secureStorageAccess.get(DualisUsername);
    var password = await _secureStorageAccess.get(DualisPassword);
    return Credentials(username ?? "", password ?? "");
  }

  Future<void> clearDualisCredentials() async {
    await _secureStorageAccess.set(DualisUsername, "");
    await _secureStorageAccess.set(DualisPassword, "");
  }

  Future<bool> getStoreDualisCredentials() async {
    return await _preferencesAccess.get<bool>(DualisStoreCredentials) ?? false;
  }

  Future<void> setStoreDualisCredentials(bool value) async {
    await _preferencesAccess.set<bool>(DualisStoreCredentials, value);
  }

  Future<DateTime?> getDualisLastRefreshAt() async {
    final storedMs = await _preferencesAccess.get<int>(DualisLastRefreshAt);
    if (storedMs == null || storedMs <= 0) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(storedMs);
  }

  Future<void> setDualisLastRefreshAt(DateTime value) async {
    await _preferencesAccess.set<int>(
      DualisLastRefreshAt,
      value.millisecondsSinceEpoch,
    );
  }

  Future<String> getLastViewedSemester() async {
    return await _preferencesAccess.get<String>(LastViewedSemester) ?? "";
  }

  Future<void> setLastViewedSemester(String lastViewedSemester) async {
    await _preferencesAccess.set<String>(
      LastViewedSemester,
      lastViewedSemester,
    );
  }

  Future<String> getLastViewedDateEntryDatabase() async {
    return await _preferencesAccess.get<String>(LastViewedDateEntryDatabase) ??
        "";
  }

  Future<void> setLastViewedDateEntryDatabase(String value) async {
    await _preferencesAccess.set<String>(LastViewedDateEntryDatabase, value);
  }

  Future<String> getLastViewedDateEntryYear() async {
    return await _preferencesAccess.get<String>(LastViewedDateEntryYear) ?? "";
  }

  Future<void> setLastViewedDateEntryYear(String value) async {
    await _preferencesAccess.set<String>(LastViewedDateEntryYear, value);
  }

  Future<int> getScheduleSourceType() async {
    final type = await _preferencesAccess.get<int>(ScheduleSourceType) ?? 0;
    return type >= 0 && type < schedule_sources.ScheduleSourceType.values.length
        ? type
        : schedule_sources.ScheduleSourceType.None.index;
  }

  Future<String> getIcalUrl() async {
    return await _preferencesAccess.get<String>(ScheduleIcalUrl) ?? "";
  }

  Future<bool> getPrettifySchedule() async {
    return await _preferencesAccess.get<bool>(PrettifySchedule) ?? true;
  }

  Future<void> setPrettifySchedule(bool value) {
    return _preferencesAccess.set<bool>(PrettifySchedule, value);
  }

  Future<bool> getSynchronizeScheduleWithCalendar() async {
    return await _preferencesAccess.get<bool>(
          SynchronizeScheduleWithCalendar,
        ) ??
        true;
  }

  Future<void> setSynchronizeScheduleWithCalendar(bool value) {
    return _preferencesAccess.set<bool>(SynchronizeScheduleWithCalendar, value);
  }

  Future<bool> getDidShowWidgetHelpDialog() async {
    return await _preferencesAccess.get<bool>(DidShowWidgetHelpDialog) ?? false;
  }

  Future<void> setDidShowWidgetHelpDialog(bool value) {
    return _preferencesAccess.set<bool>(DidShowWidgetHelpDialog, value);
  }

  Future<bool> getUseDhMineForDates() async {
    return await _preferencesAccess.get<bool>(UseDhMineForDates) ?? false;
  }

  final _dateSourceChanges = StreamController<bool>.broadcast();
  Stream<bool> get dateSourceChanges => _dateSourceChanges.stream;

  Future<void> setUseDhMineForDates(bool value) async {
    await _preferencesAccess.set<bool>(UseDhMineForDates, value);
    _dateSourceChanges.add(value);
  }

  Future<String?> getSelectedCanteenLocationId() async {
    return await _preferencesAccess.get<String>(SelectedCanteenLocationId);
  }

  Future<String?> getCachedCanteenLocationId() async {
    return await _preferencesAccess.get<String>(CachedCanteenLocationId);
  }

  Future<String?> getRaplaImportantEventsCache() async {
    return await _preferencesAccess.get<String>(RaplaImportantEventsCache);
  }

  Future<void> setRaplaImportantEventsCache(String value) async {
    return _preferencesAccess.set<String>(RaplaImportantEventsCache, value);
  }

  Future<String?> getRaplaImportantEventsWindowEnd() async {
    return await _preferencesAccess.get<String>(RaplaImportantEventsWindowEnd);
  }

  Future<void> setRaplaImportantEventsWindowEnd(String value) async {
    return _preferencesAccess.set<String>(RaplaImportantEventsWindowEnd, value);
  }

  Future<bool> getIsAppAttended() async {
    final storedMs = await _preferencesAccess.get<int>(IsAppAttendedAt) ?? 0;
    if (storedMs <= 0) return false;
    final lastSeen = DateTime.fromMillisecondsSinceEpoch(storedMs);
    return DateTime.now().difference(lastSeen) < _appAttendedStaleness;
  }

  Future<void> setIsAppAttended(bool value) async {
    final ms = value ? DateTime.now().millisecondsSinceEpoch : 0;
    return _preferencesAccess.set<int>(IsAppAttendedAt, ms);
  }

  Future<void> set<T>(String key, T value) async {
    return _preferencesAccess.set<T>(key, value);
  }

  Future<T?> get<T>(String key) async {
    return _preferencesAccess.get<T>(key);
  }

  Future<int> getAppLaunchCounter() async {
    return await _preferencesAccess.get<int>("AppLaunchCount") ?? 0;
  }

  Future<void> setAppLaunchCounter(int value) async {
    return await _preferencesAccess.set<int>("AppLaunchCount", value);
  }

  Future<int> getNextRateInStoreLaunchCount() async {
    return await _preferencesAccess.get<int>("NextRateInStoreLaunchCount") ??
        RateInStoreLaunchAfter;
  }

  Future<void> setNextRateInStoreLaunchCount(int value) async {
    return await _preferencesAccess.set<int>(
      "NextRateInStoreLaunchCount",
      value,
    );
  }

  Future<bool> getDidShowDonateDialog() async {
    return await _preferencesAccess.get<bool>("DidShowDonateDialog") ?? false;
  }

  Future<void> setDidShowDonateDialog(bool value) {
    return _preferencesAccess.set<bool>("DidShowDonateDialog", value);
  }

  Future<bool> getHasPurchasedSomething() async {
    return await _preferencesAccess.get<bool>("HasPurchasedSomething") ?? false;
  }

  Future<void> setHasPurchasedSomething(bool value) {
    return _preferencesAccess.set<bool>("HasPurchasedSomething", value);
  }
}
