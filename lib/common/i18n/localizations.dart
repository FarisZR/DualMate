import 'package:dualmate/common/i18n/localization_strings_de.dart';
import 'package:dualmate/common/i18n/localization_strings_en.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';

class L {
  String get loading => _getValue('loading');
  String get timetableCustomize => _getValue('timetableCustomize');
  String get timetableDescription => _getValue('timetableDescription');
  String get timetableMainCourse => _getValue('timetableMainCourse');
  String get timetableAdditional => _getValue('timetableAdditional');
  String get timetableSelectedCount => _getValue('timetableSelectedCount');
  String get timetableAdd => _getValue('timetableAdd');
  String get timetableAddDescription => _getValue('timetableAddDescription');
  String get timetableSave => _getValue('timetableSave');
  String get timetableEdit => _getValue('timetableEdit');
  String get timetableRemove => _getValue('timetableRemove');
  String get timetableRemoveTitle => _getValue('timetableRemoveTitle');
  String get timetableRemoveMessage => _getValue('timetableRemoveMessage');
  String get timetableOptions => _getValue('timetableOptions');
  String get timetableRefresh => _getValue('timetableRefresh');
  String get timetableNoModules => _getValue('timetableNoModules');
  String get timetableLoadError => _getValue('timetableLoadError');
  String get timetableLoadingLessons => _getValue('timetableLoadingLessons');
  String get timetableSaveError => _getValue('timetableSaveError');
  String get timetableDuplicate => _getValue('timetableDuplicate');
  String get timetableRetry => _getValue('timetableRetry');
  String get timetableDiscardTitle => _getValue('timetableDiscardTitle');
  String get timetableDiscardMessage => _getValue('timetableDiscardMessage');
  String get timetableDiscard => _getValue('timetableDiscard');
  String get timetableClassName => _getValue('timetableClassName');
  String get timetableSource => _getValue('timetableSource');
  String get timetableUrl => _getValue('timetableUrl');
  String get timetableRequired => _getValue('timetableRequired');
  String get timetableInvalidUrl => _getValue('timetableInvalidUrl');
  final Locale locale;
  late String _language;

  L(this.locale) {
    _language = locale.languageCode.substring(0, 2);

    if (!_localizedValues.containsKey(_language)) {
      _language = "en";
    }
  }

  String get scheduleEntryDetailFrom => _getValue("scheduleEntryDetailFrom");

  String get scheduleEntryDetailTo => _getValue("scheduleEntryDetailTo");

  String get scheduleEntryDetailHideClass =>
      _getValue("scheduleEntryDetailHideClass");

  String get scheduleEntryDetailClassHidden =>
      _getValue("scheduleEntryDetailClassHidden");

  String get scheduleEntryDetailUndo => _getValue("scheduleEntryDetailUndo");

  String get pageWeekOverviewTitle => _getValue("pageWeekOverviewTitle");

  String get scheduleBackToCurrentWeek =>
      _getValue("scheduleBackToCurrentWeek");
  String get schedulePreviousWeek => _getValue("schedulePreviousWeek");
  String get scheduleNextWeek => _getValue("scheduleNextWeek");
  String get scheduleWeekIncomplete => _getValue("scheduleWeekIncomplete");
  String get timetableNoClassesSelectedTitle => _getValue("timetableNoClassesSelectedTitle");
  String get timetableNoClassesSelectedMessage => _getValue("timetableNoClassesSelectedMessage");
  String get timetableIncludeAllClasses => _getValue("timetableIncludeAllClasses");
  String get timetableSaveAnyway => _getValue("timetableSaveAnyway");
  String get loginUsernameRequired => _getValue("loginUsernameRequired");
  String get loginPasswordRequired => _getValue("loginPasswordRequired");
  String get canteenNoFilterMatches => _getValue("canteenNoFilterMatches");
  String get canteenShowAllMeals => _getValue("canteenShowAllMeals");
  String get canteenMealNotesTitle => _getValue("canteenMealNotesTitle");
  String get canteenMealDetailsHint => _getValue("canteenMealDetailsHint");
  String get scheduleQueryIncompleteMessage => _getValue("scheduleQueryIncompleteMessage");
  String get onboardingIcalUrlInvalid => _getValue("onboardingIcalUrlInvalid");
  String get scheduleInvalidSourceBannerMessage => _getValue("scheduleInvalidSourceBannerMessage");
  String get scheduleInvalidSourceFix => _getValue("scheduleInvalidSourceFix");
  String get scheduleWeekLoadFailed => _getValue("scheduleWeekLoadFailed");
  String get scheduleRetry => _getValue("scheduleRetry");

  String get noConnectionMessage => _getValue("noConnectionMessage");

  String get settingsViewSourceCode => _getValue("settingsViewSourceCode");

  String get settingsPrivacyPolicy => _getValue("settingsPrivacyPolicy");

  String get applicationName => _getValue("applicationName");

  String get applicationLegalese => _getValue("applicationLegalese");

  String get settingsAbout => _getValue("settingsAbout");

  String get settingsAboutTitle => _getValue("settingsAboutTitle");

  String get settingsColorMode => _getValue("settingsColorMode");

  String get settingsDesign => _getValue("settingsDesign");

  String get settingsScheduleSourceUrl =>
      _getValue("settingsScheduleSourceUrl");

  String get settingsScheduleSourceTitle =>
      _getValue("settingsScheduleSourceTitle");

  String get settingsPageTitle => _getValue("settingsPageTitle");

  String get scheduleEntryTypePublicHoliday =>
      _getValue("scheduleEntryTypePublicHoliday");

  String get scheduleEntryTypeClass => _getValue("scheduleEntryTypeClass");

  String get scheduleEntryTypeExam => _getValue("scheduleEntryTypeExam");

  String get scheduleEntryTypeOnline => _getValue("scheduleEntryTypeOnline");

  String get scheduleEntryTypeSpecialEvent =>
      _getValue("scheduleEntryTypeSpecialEvent");

  String get scheduleEntryTypeUnknown => _getValue("scheduleEntryTypeUnknown");

  String get notificationNextClassNoNextClassMessage =>
      _getValue("notificationNextClassNoNextClassMessage");

  String get notificationNextClassNextClassAtMessage =>
      _getValue("notificationNextClassNextClassAtMessage");

  String get notificationNextClassTomorrow =>
      _getValue("notificationNextClassTomorrow");

  String get notificationNextClassTitle =>
      _getValue("notificationNextClassTitle");

  String get disclaimer => _getValue("disclaimer");

  String get calendarSyncPageTitle => _getValue("calendarSyncPageTitle");

  String get calendarSyncPageSubtitle => _getValue("calendarSyncPageSubtitle");

  String get calendarSyncPageEndSync => _getValue("calendarSyncPageEndSync");

  String get calendarSyncPageBeginSync =>
      _getValue("calendarSyncPageBeginSync");

  String get notificationScheduleChangedNewClass =>
      _getValue("notificationScheduleChangedNewClass");

  String get notificationScheduleChangedNewClassTitle =>
      _getValue("notificationScheduleChangedNewClassTitle");

  String get notificationScheduleChangedRemovedClass =>
      _getValue("notificationScheduleChangedRemovedClass");

  String get notificationScheduleChangedRemovedClassTitle =>
      _getValue("notificationScheduleChangedRemovedClassTitle");

  String get notificationScheduleChangedClass =>
      _getValue("notificationScheduleChangedClass");

  String get notificationScheduleChangedClassTitle =>
      _getValue("notificationScheduleChangedClassTitle");

  String get settingsNotificationsTitle =>
      _getValue("settingsNotificationsTitle");

  String get settingsNotificationsLoading =>
      _getValue("settingsNotificationsLoading");

  String get settingsNotificationsUnavailable =>
      _getValue("settingsNotificationsUnavailable");

  String get settingsNotificationsNextDay =>
      _getValue("settingsNotificationsNextDay");

  String get settingsNotificationsScheduleChange =>
      _getValue("settingsNotificationsScheduleChange");

  String get scheduleNavigationLabel => _getValue("scheduleNavigationLabel");

  String get screenScheduleTitle => _getValue("screenScheduleTitle");

  String get screenCanteenTitle => _getValue("screenCanteenTitle");

  String get dualisExamResultsExamColumnHeader =>
      _getValue("dualisExamResultsExamColumnHeader");

  String get dualisExamResultsCreditsColumnHeader =>
      _getValue("dualisExamResultsCreditsColumnHeader");

  String get dualisExamResultsGradeColumnHeader =>
      _getValue("dualisExamResultsGradeColumnHeader");

  String get dualisOverviewPassedColumnHeader =>
      _getValue("dualisOverviewPassedColumnHeader");

  String get dualisExamResultsSemesterSelect =>
      _getValue("dualisExamResultsSemesterSelect");

  String get dualisExamResultsTitle => _getValue("dualisExamResultsTitle");

  String get dualisOverviewGradeColumnHeader =>
      _getValue("dualisOverviewGradeColumnHeader");

  String get dualisOverviewCreditsColumnHeader =>
      _getValue("dualisOverviewCreditsColumnHeader");

  String get dualisOverviewModuleColumnHeader =>
      _getValue("dualisOverviewModuleColumnHeader");

  String get dualisOverviewModuleGrades =>
      _getValue("dualisOverviewModuleGrades");

  String get dualisOverviewCredits => _getValue("dualisOverviewCredits");

  String get dualisOverviewGpaMainModules =>
      _getValue("dualisOverviewGpaMainModules");

  String get dualisOverviewGpaTotalModules =>
      _getValue("dualisOverviewGpaTotalModules");

  String get dualisOverview => _getValue("dualisOverview");

  String get screenDualisTitle => _getValue("screenDualisTitle");

  String get pageDualisExams => _getValue("pageDualisExams");

  String get pageDualisOverview => _getValue("pageDualisOverview");

  String get dualisLoginFailed => _getValue("dualisLoginFailed");

  String get dualisLogin => _getValue("dualisLogin");

  String get loginUsername => _getValue("loginUsername");

  String get loginPassword => _getValue("loginPassword");

  String get loginButton => _getValue("loginButton");

  String get rateDialogRateNowButton => _getValue("rateDialogRateNowButton");

  String get rateDialogRateLaterButton =>
      _getValue("rateDialogRateLaterButton");

  String get rateDialogDoNotRateButton =>
      _getValue("rateDialogDoNotRateButton");

  String get rateDialogMessage => _getValue("rateDialogMessage");

  String get rateDialogTitle => _getValue("rateDialogTitle");

  String get dualisStoreCredentials => _getValue("dualisStoreCredentials");

  String get onboardingFinishButton => _getValue("onboardingFinishButton");

  String get onboardingNextButton => _getValue("onboardingNextButton");

  String get onboardingSkipButton => _getValue("onboardingSkipButton");

  String get onboardingBackButton => _getValue("onboardingBackButton");

  String get onboardingFunctionSwitchDualis =>
      _getValue("onboardingFunctionSwitchDualis");

  String get onboardingFunctionSwitchRapla =>
      _getValue("onboardingFunctionSwitchRapla");

  String get onboardingFunctionSwitchTitle =>
      _getValue("onboardingFunctionSwitchTitle");

  String get onboardingRaplaPageTitle => _getValue("onboardingRaplaPageTitle");

  String get onboardingRaplaPageDescription =>
      _getValue("onboardingRaplaPageDescription");

  String get onboardingRaplaUrlInvalid =>
      _getValue("onboardingRaplaUrlInvalid");

  String get onboardingRaplaUrlHint => _getValue("onboardingRaplaUrlHint");

  String get onboardingRaplaUrlPaste => _getValue("onboardingRaplaUrlPaste");

  String get onboardingDualisPageDescription =>
      _getValue("onboardingDualisPageDescription");

  String get onboardingDualisPageTitle =>
      _getValue("onboardingDualisPageTitle");

  String get onboardingDualisTestButton =>
      _getValue("onboardingDualisTestButton");

  String get onboardingDualisWrongCredentials =>
      _getValue("onboardingDualisWrongCredentials");

  String get dateManagementTableHeaderDate =>
      _getValue("dateManagementTableHeaderDate");

  String get dateManagementTableHeaderYear =>
      _getValue("dateManagementTableHeaderYear");

  String get dateManagementTableHeaderDescription =>
      _getValue("dateManagementTableHeaderDescription");

  String get pageDateManagementTitle => _getValue("pageDateManagementTitle");

  String get dateManagementCheckBoxPassedDates =>
      _getValue("dateManagementCheckBoxPassedDates");

  String get dateManagementCheckBoxFutureDates =>
      _getValue("dateManagementCheckBoxFutureDates");

  String get dateManagementDropDownYear =>
      _getValue("dateManagementDropDownYear");

  String get dateManagementDropDownDatabase =>
      _getValue("dateManagementDropDownDatabase");

  String get dateManagementChipOnlyPassed =>
      _getValue("dateManagementChipOnlyPassed");

  String get dateManagementChipOnlyFuture =>
      _getValue("dateManagementChipOnlyFuture");

  String get dateManagementChipFutureAndPast =>
      _getValue("dateManagementChipFutureAndPast");

  String get dialogOk => _getValue("dialogOk");

  String get dialogCancel => _getValue("dialogCancel");

  String get dialogSetRaplaUrlTitle => _getValue("dialogSetRaplaUrlTitle");

  String get dialogCalendarAccessNotGranted =>
      _getValue("dialogCalendarAccessNotGranted");

  String get dialogTitleCalendarAccessNotGranted =>
      _getValue("dialogTitleCalendarAccessNotGranted");

  String get scheduleEmptyStateSetUrl => _getValue("scheduleEmptyStateSetUrl");

  String get scheduleEmptyStateBannerMessage =>
      _getValue("scheduleEmptyStateBannerMessage");

  String get helpButtonTooltip => _getValue("helpButtonTooltip");

  String get logoutButtonTooltip => _getValue("logoutButtonTooltip");

  String get scheduleHelpDialogContent =>
      _getValue("scheduleHelpDialogContent");

  String get scheduleHelpDialogTitle => _getValue("scheduleHelpDialogTitle");

  String get dualisHelpDialogContent => _getValue("dualisHelpDialogContent");

  String get dualisHelpDialogTitle => _getValue("dualisHelpDialogTitle");

  String get dateManagementHelpDialogContent =>
      _getValue("dateManagementHelpDialogContent");

  String get dateManagementHelpDialogTitle =>
      _getValue("dateManagementHelpDialogTitle");

  String get dateManagementExportToCalendar =>
      _getValue("dateManagementExportToCalendar");

  String get dateManagementExportToCalendarConfirm =>
      _getValue("dateManagementExportToCalendarConfirm");

  String get dateManagementExportToCalendarDescription =>
      _getValue("dateManagementExportToCalendarDescription");

  String get dateManagementRaplaMissing =>
      _getValue("dateManagementRaplaMissing");

  String get dateManagementEmptyStateBannerMessage =>
      _getValue("dateManagementEmptyStateBannerMessage");

  String get dateManagementRaplaEmpty => _getValue("dateManagementRaplaEmpty");

  String get dateManagementAgendaRangeConnector =>
      _getValue("dateManagementAgendaRangeConnector");

  String get dateManagementAgendaPast => _getValue("dateManagementAgendaPast");

  String get scheduleQueryFailedMessage =>
      _getValue("scheduleQueryFailedMessage");

  String get retry => _getValue("retry");

  String get noMoreEvents => _getValue("noMoreEvents");

  String get scheduleQueryFailedOpenInBrowser =>
      _getValue("scheduleQueryFailedOpenInBrowser");

  String get scheduleLoadingLatest => _getValue("scheduleLoadingLatest");

  String get onboardingScheduleSourceTitle =>
      _getValue("onboardingScheduleSourceTitle");

  String get onboardingScheduleSourceDescription =>
      _getValue("onboardingScheduleSourceDescription");

  String get scheduleSourceTypeRapla => _getValue("scheduleSourceTypeRapla");

  String get scheduleSourceTypeDualis => _getValue("scheduleSourceTypeDualis");

  String get scheduleSourceTypeNone => _getValue("scheduleSourceTypeNone");

  String get settingsSetupScheduleSource =>
      _getValue("settingsSetupScheduleSource");

  String get settingsUseDhMineDates => _getValue("settingsUseDhMineDates");

  String get onboardingDualisSourceDescription =>
      _getValue("onboardingDualisSourceDescription");

  String get onboardingIcalPageDescription =>
      _getValue("onboardingIcalPageDescription");

  String get onboardingIcalPageTitle => _getValue("onboardingIcalPageTitle");

  String get onboardingIcalUrlHint => _getValue("onboardingIcalUrlHint");

  String get scheduleSourceTypeIcal => _getValue("scheduleSourceTypeIcal");

  String get settingsPrettifySchedule => _getValue("settingsPrettifySchedule");

  String get widgetHelpDialogMessage => _getValue("widgetHelpDialogMessage");

  String get widgetHelpDialogTitle => _getValue("widgetHelpDialogTitle");

  String get exactAlarmPermissionTitle =>
      _getValue("exactAlarmPermissionTitle");

  String get exactAlarmPermissionMessage =>
      _getValue("exactAlarmPermissionMessage");

  String get exactAlarmPermissionAllow =>
      _getValue("exactAlarmPermissionAllow");

  String get exactAlarmPermissionLater =>
      _getValue("exactAlarmPermissionLater");

  String get classReminderTooltipAdd => _getValue("classReminderTooltipAdd");
  String get classReminderTooltipEdit => _getValue("classReminderTooltipEdit");
  String get classReminderSheetTitle => _getValue("classReminderSheetTitle");
  String get classReminderFiveMinutes => _getValue("classReminderFiveMinutes");
  String get classReminderFifteenMinutes =>
      _getValue("classReminderFifteenMinutes");
  String get classReminderThirtyMinutes =>
      _getValue("classReminderThirtyMinutes");
  String get classReminderOneHour => _getValue("classReminderOneHour");
  String get classReminderCustom => _getValue("classReminderCustom");
  String get classReminderCustomMinutes =>
      _getValue("classReminderCustomMinutes");
  String get classReminderThisOccurrence =>
      _getValue("classReminderThisOccurrence");
  String get classReminderEveryOccurrence =>
      _getValue("classReminderEveryOccurrence");
  String get classReminderMatchingTitle =>
      _getValue("classReminderMatchingTitle");
  String get classReminderMatchingDescription =>
      _getValue("classReminderMatchingDescription");
  String get classReminderSave => _getValue("classReminderSave");
  String get classReminderRemove => _getValue("classReminderRemove");
  String get classReminderPermissionTitle =>
      _getValue("classReminderPermissionTitle");
  String get classReminderPermissionMessage =>
      _getValue("classReminderPermissionMessage");
  String get classReminderPermissionCancel =>
      _getValue("classReminderPermissionCancel");
  String get classReminderPermissionOpenSettings =>
      _getValue("classReminderPermissionOpenSettings");
  String get classReminderPausedTitle => _getValue("classReminderPausedTitle");
  String get classReminderPausedMessage =>
      _getValue("classReminderPausedMessage");
  String get classReminderFixPermissions =>
      _getValue("classReminderFixPermissions");
  String get classReminderMissedTitle => _getValue("classReminderMissedTitle");
  String get classReminderMissedMessage =>
      _getValue("classReminderMissedMessage");
  String get classReminderBatterySettings =>
      _getValue("classReminderBatterySettings");
  String get classReminderDismiss => _getValue("classReminderDismiss");
  String get classReminderSourceChangeTitle =>
      _getValue("classReminderSourceChangeTitle");
  String get classReminderSourceChangeMessage =>
      _getValue("classReminderSourceChangeMessage");
  String get classReminderSourceChangeCancel =>
      _getValue("classReminderSourceChangeCancel");
  String get classReminderSourceChangeConfirm =>
      _getValue("classReminderSourceChangeConfirm");

  String get donateButtonTitle => _getValue("donateButtonTitle");

  String get donateButtonSubtitle => _getValue("donateButtonSubtitle");

  String get donateDialogMessage => _getValue("donateDialogMessage");

  String get donateDialogTitle => _getValue("donateDialogTitle");

  String get donateDialogPositiveButton =>
      _getValue("donateDialogPositiveButton");

  String get donateDialogNegativeButton =>
      _getValue("donateDialogNegativeButton");

  String get examPending => _getValue("examPending");
  String get examPassed => _getValue("examPassed");

  String get examNotPassed => _getValue("examNotPassed");

  String get settingsWidgetPurchase => _getValue("settingsWidgetPurchase");

  String get settingsWidgetDidPurchase =>
      _getValue("settingsWidgetDidPurchase");

  String get settingsDeveloperTitle => _getValue("settingsDeveloperTitle");

  String get settingsDeveloperSubtitle =>
      _getValue("settingsDeveloperSubtitle");

  String get settingsPerformanceOverlay =>
      _getValue("settingsPerformanceOverlay");

  String get settingsDeveloperReplayOnboarding =>
      _getValue("settingsDeveloperReplayOnboarding");

  String get selectThemeDialogTitle => _getValue("selectThemeDialogTitle");
  String get selectThemeLight => _getValue("selectThemeLight");
  String get selectThemeDark => _getValue("selectThemeDark");
  String get selectThemeSystem => _getValue("selectThemeSystem");

  String get filterTitle => _getValue("filterTitle");

  String get filterReminderHideTitle => _getValue("filterReminderHideTitle");
  String get filterReminderHideMessage =>
      _getValue("filterReminderHideMessage");
  String get filterReminderKeep => _getValue("filterReminderKeep");
  String get filterReminderRemove => _getValue("filterReminderRemove");

  String get canteenFilterAll => _getValue("canteenFilterAll");
  String get canteenFilterNoPork => _getValue("canteenFilterNoPork");
  String get canteenFilterVegetarian => _getValue("canteenFilterVegetarian");
  String get canteenFilterVegan => _getValue("canteenFilterVegan");
  String get canteenPreviousDay => _getValue("canteenPreviousDay");
  String get canteenNextDay => _getValue("canteenNextDay");
  String get canteenNoMenuToday => _getValue("canteenNoMenuToday");
  String get canteenLoadError => _getValue("canteenLoadError");
  String get canteenCategoryWahlessen => _getValue("canteenCategoryWahlessen");

  String get lastUpdatedLabel => _getValue("lastUpdatedLabel");
  String get canteenHelpDialogTitle => _getValue("canteenHelpDialogTitle");
  String get canteenHelpDialogContent => _getValue("canteenHelpDialogContent");
  String get onboardingCanteenLocationTitle =>
      _getValue("onboardingCanteenLocationTitle");
  String get onboardingCanteenLocationDescription =>
      _getValue("onboardingCanteenLocationDescription");
  String get onboardingCanteenLocationRequired =>
      _getValue("onboardingCanteenLocationRequired");
  String get settingsCanteenTitle => _getValue("settingsCanteenTitle");
  String get settingsSetupCanteenLocation =>
      _getValue("settingsSetupCanteenLocation");
  String get canteenPoweredByDhbwApp => _getValue("canteenPoweredByDhbwApp");

  String get timetableRenameKeptSingle =>
      _getValue("timetableRenameKeptSingle");
  String get timetableRenameKeptMultiple =>
      _getValue("timetableRenameKeptMultiple");
  String get timetableRenameReviewTitle =>
      _getValue("timetableRenameReviewTitle");
  String get timetableRenameReviewTitleMultiple =>
      _getValue("timetableRenameReviewTitleMultiple");
  String get timetableRenameReviewMessage =>
      _getValue("timetableRenameReviewMessage");
  String get timetableRenameReviewShow =>
      _getValue("timetableRenameReviewShow");
  String get timetableRenameReviewIgnore =>
      _getValue("timetableRenameReviewIgnore");
  String get timetableRenameReviewToggleHandle =>
      _getValue("timetableRenameReviewToggleHandle");
  String get timetableModuleNotInSchedule =>
      _getValue("timetableModuleNotInSchedule");

  static L of(BuildContext context) {
    return Localizations.of<L>(context, L)!;
  }

  static final Map<String, Map<String, String>> _localizedValues = {
    "de": de,
    "en": en,
  };

  String _getValue(String key) {
    return _localizedValues[_language]?[key] ?? "";
  }

  String getValue(String key) => _getValue(key);
}

class LocalizationDelegate extends LocalizationsDelegate<L> {
  const LocalizationDelegate();

  @override
  bool isSupported(Locale locale) => ['de', 'en'].contains(locale.languageCode);

  @override
  Future<L> load(Locale locale) {
    return SynchronousFuture<L>(L(locale));
  }

  @override
  bool shouldReload(LocalizationDelegate old) => false;
}
