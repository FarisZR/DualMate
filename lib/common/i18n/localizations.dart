import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// App strings. Every message holds its English and German text; any locale
/// whose language code does not start with `de` falls back to English.
class L {
  L(this.locale) : _isGerman = locale.languageCode.startsWith('de');

  final Locale locale;
  final bool _isGerman;

  static L of(BuildContext context) => Localizations.of<L>(context, L)!;

  String _text(String english, String german) => _isGerman ? german : english;

  String get loading => _text('Loading', 'Wird geladen');
  String get timetableCustomize =>
      _text('Customize timetable', 'Stundenplan anpassen');
  String get timetableMainCourse => _text('Main course', 'Hauptkurs');
  String get timetableAdditional =>
      _text('Additional timetable', 'Zusätzlicher Stundenplan');
  String get timetableSelectedCount => _text(
    '{selected} of {total} selected',
    '{selected} von {total} ausgewählt',
  );
  String get timetableAdd => _text('Add timetable', 'Stundenplan hinzufügen');
  String get timetableAddDescription => _text(
    'Choose a timetable source.',
    'Wähle die Quelle für deinen Stundenplan.',
  );
  String get timetableSave => _text('Save changes', 'Änderungen speichern');
  String get timetableDone => _text('Done', 'Fertig');
  String get timetableEdit => _text('Edit timetable', 'Stundenplan bearbeiten');
  String get timetableRemove =>
      _text('Remove timetable', 'Stundenplan entfernen');
  String get timetableRemoveTitle =>
      _text('Remove {name}?', '{name} entfernen?');
  String get timetableRemoveMessage => _text(
    'Its lessons and reminders will be removed when you save changes.',
    'Die zugehörigen Lehrveranstaltungen und Erinnerungen werden beim Speichern entfernt.',
  );
  String get timetableOptions =>
      _text('Timetable options', 'Stundenplanoptionen');
  String get timetableRefresh => _text('Load modules', 'Module laden');
  String get timetableNoModules => _text(
    'No modules cached yet. Load the next three months to choose modules.',
    'Noch keine Module gespeichert. Lade die nächsten drei Monate, um Module auszuwählen.',
  );
  String get timetableLoadError => _text(
    'Could not load the timetable. Check the source or try again when online.',
    'Der Stundenplan konnte nicht geladen werden. Prüfe die Quelle oder versuche es erneut, sobald du online bist.',
  );
  String get timetableLoadingLessons =>
      _text('Loading lessons…', 'Lehrveranstaltungen werden geladen…');
  String get timetableSaveError => _text(
    'Could not finish saving. Please try again.',
    'Speichern konnte nicht abgeschlossen werden. Bitte versuche es erneut.',
  );
  String get timetableDuplicate => _text(
    'This timetable has already been added.',
    'Dieser Stundenplan wurde bereits hinzugefügt.',
  );
  String get timetableRetry => _text('Try again', 'Erneut versuchen');
  String get timetableDiscardTitle =>
      _text('Discard changes?', 'Änderungen verwerfen?');
  String get timetableDiscardMessage => _text(
    'Your timetable has unsaved changes.',
    'Dein Stundenplan enthält ungespeicherte Änderungen.',
  );
  String get timetableDiscard => _text('Discard', 'Verwerfen');
  String get timetableClassName => _text('Class name', 'Kursname');
  String get timetableSource => _text('Source', 'Quelle');
  String get timetableUrl => _text('Timetable URL', 'Stundenplan-URL');
  String get timetableRequired =>
      _text('Enter a class name.', 'Gib einen Kursnamen ein.');
  String get timetableInvalidUrl => _text(
    'Enter a valid timetable URL.',
    'Gib eine gültige Stundenplan-URL ein.',
  );
  String get scheduleEntryDetailHideClass =>
      _text('Hide class', 'Kurs ausblenden');
  String get scheduleEntryDetailClassHidden =>
      _text('{className} hidden', '{className} ausgeblendet');
  String get scheduleEntryDetailUndo => _text('Undo', 'Rückgängig');
  String get scheduleBackToCurrentWeek =>
      _text('Current week', 'Aktuelle Woche');
  String get scheduleWeekIncomplete => _text(
    'Some classes may be missing.',
    'Einige Vorlesungen fehlen eventuell.',
  );
  String get timetableNoClassesSelectedTitle =>
      _text('No classes selected', 'Keine Vorlesungen ausgewählt');
  String get timetableNoClassesSelectedMessage => _text(
    'You haven\'t selected any classes from {names}, so none of them will appear in your schedule.',
    'Du hast keine Vorlesungen aus {names} ausgewählt, daher erscheinen sie nicht in deinem Stundenplan.',
  );
  String get timetableIncludeAllClasses =>
      _text('Include all classes', 'Alle Vorlesungen übernehmen');
  String get timetableSaveAnyway => _text('Save anyway', 'Trotzdem speichern');
  String get loginUsernameRequired =>
      _text('Enter your username.', 'Gib deinen Benutzernamen ein.');
  String get loginPasswordRequired =>
      _text('Enter your password.', 'Gib dein Passwort ein.');
  String get canteenNoFilterMatches => _text(
    'No meals match this filter today',
    'Heute gibt es keine Gerichte für diesen Filter',
  );
  String get canteenShowAllMeals =>
      _text('Show all meals', 'Alle Gerichte anzeigen');
  String get canteenMealNotesTitle =>
      _text('Allergens and additives', 'Allergene und Zusatzstoffe');
  String get canteenMealDetailsHint =>
      _text('Show details', 'Details anzeigen');
  String get scheduleQueryIncompleteMessage => _text(
    'Some classes couldn\'t be updated, so this week may be incomplete. DualMate will keep trying.',
    'Einige Vorlesungen konnten nicht aktualisiert werden, daher ist diese Woche eventuell unvollständig. DualMate versucht es weiter.',
  );
  String get onboardingIcalUrlInvalid => _text(
    'Enter a calendar link that starts with https:// or webcal://',
    'Gib einen Kalenderlink ein, der mit https:// oder webcal:// beginnt',
  );
  String get scheduleInvalidSourceBannerMessage => _text(
    'Your timetable link can\'t be opened. Check the link in your timetables.',
    'Dein Stundenplan-Link kann nicht geöffnet werden. Prüfe den Link in deinen Stundenplänen.',
  );
  String get scheduleInvalidSourceFix => _text('Check link', 'Link prüfen');
  String get scheduleWeekLoadFailed => _text(
    'Couldn\'t load this week. Check your connection.',
    'Diese Woche konnte nicht geladen werden. Prüfe deine Verbindung.',
  );
  String get scheduleRetry => _text('Retry', 'Erneut versuchen');
  String get noConnectionMessage =>
      _text('No connection!', 'Keine Verbindung!');
  String get settingsViewSourceCode =>
      _text('View the source code on GitHub', 'Quellcode auf GitHub ansehen');
  String get settingsPrivacyPolicy =>
      _text('Privacy policy', 'Datenschutzerklärung');
  String get applicationName => _text('DualMate', 'DualMate');
  String get applicationLegalese => _text(
    'Developed by FarisZR, based on the work of Benedikt Kolb. This is not an official app of the DHBW.',
    'Entwickelt von FarisZR, basierend auf der Arbeit von Benedikt Kolb. Dies ist keine offizielle App der DHBW und wird in Eigeninitiative entwickelt.',
  );
  String get settingsAbout => _text('About this app', 'Über DualMate');
  String get settingsAboutTitle => _text('About', 'Über');
  String get settingsColorMode => _text('Color mode', 'Farbmodus');
  String get settingsDesign => _text('Theme', 'Aussehen');
  String get settingsScheduleSourceTitle => _text('Schedule', 'Vorlesungsplan');
  String get settingsPageTitle => _text('Settings', 'Einstellungen');
  String get notificationNextClassNextClassAtMessage => _text(
    'The next class is %0 at %1!',
    'Die nächste Vorlesung ist %0 um %1!',
  );
  String get notificationNextClassTomorrow => _text(
    'Tomorrow starts with %0 at %1!',
    'Morgen geht\'s los mit %0 um %1!',
  );
  String get notificationNextClassTitle =>
      _text('Next class', 'Nächste Vorlesung');
  String get disclaimer => _text(
    'This is not an official DHBW app. There is no warranty for the correctness and completeness of the displayed data!',
    'Dies ist keine offizielle App der DHBW. Es besteht keine Garantie für Korrektheit und Vollständigkeit der angezeigten Daten!',
  );
  String get calendarSyncPageTitle =>
      _text('Sync calendar', 'Kalender synchronisieren');
  String get calendarSyncPageSubtitle => _text(
    'Choose the calendar to sync your schedule to:',
    'Wähle den Kalender aus, in den der Vorlesungsplan übertragen werden soll:',
  );
  String get calendarSyncPageEndSync =>
      _text('Stop syncing', 'Synchronisation beenden');
  String get calendarSyncPageBeginSync =>
      _text('Sync calendar', 'Kalender synchronisieren');
  String get notificationScheduleChangedNewClass =>
      _text('New class: %0 on %1 at %2', 'Weitere Vorlesung: %0 am %1 um %2');
  String get notificationScheduleChangedNewClassTitle =>
      _text('New class', 'Weitere Vorlesung');
  String get notificationScheduleChangedRemovedClass =>
      _text('%0 on %1 at %2 does not take place', '%0 am %1 um %2 entfällt');
  String get notificationScheduleChangedRemovedClassTitle =>
      _text('Class does not take place', 'Vorlesung entfällt');
  String get notificationScheduleChangedClass =>
      _text('%0 (%1) changed', '%0 (%1) hat sich geändert.');
  String get notificationScheduleChangedClassTitle =>
      _text('Class changed', 'Vorlesung geändert');
  String get settingsNotificationsTitle =>
      _text('Notifications', 'Benachrichtigungen');
  String get settingsNotificationsLoading => _text(
    'Loading notification settings',
    'Benachrichtigungseinstellungen werden geladen',
  );
  String get settingsNotificationsUnavailable => _text(
    'Notification settings are unavailable',
    'Benachrichtigungseinstellungen sind nicht verfügbar',
  );
  String get settingsNotificationsNextDay =>
      _text('Notify in the evening', 'Benachrichtigung am Abend');
  String get settingsNotificationsScheduleChange => _text(
    'Notify when the schedule changed',
    'Benachrichtigung bei einer Planänderung',
  );
  String get scheduleNavigationLabel => _text('Schedule', 'Plan');
  String get screenScheduleTitle => _text('Schedule', 'Vorlesungsplan');
  String get screenCanteenTitle => _text('Canteen', 'Mensa');
  String get dualisExamResultsCreditsColumnHeader =>
      _text('Credits', 'Credits');
  String get dualisExamResultsSemesterSelect => _text('Semester', 'Semester');
  String get dualisOverviewModuleGrades => _text('Module grades', 'Modulnoten');
  String get dualisOverviewCredits => _text('Credits', 'Credits');
  String get dualisOverviewGpaMainModules =>
      _text('GPA main modules', 'GPA Hauptfächer');
  String get dualisOverviewGpaTotalModules => _text('GPA total', 'GPA gesamt');
  String get screenDualisTitle => _text('Dualis', 'Dualis');
  String get pageDualisExams => _text('Exams', 'Prüfungen');
  String get pageDualisOverview => _text('Overview', 'Notenübersicht');
  String get dualisLoginFailed =>
      _text('Failed to login', 'Anmelden fehlgeschlagen');
  String get dualisLogin => _text('Dualis login', 'Bei Dualis anmelden');
  String get loginUsername => _text('Username', 'Benutzername');
  String get loginPassword => _text('Password', 'Passwort');
  String get loginButton => _text('Login', 'Login');
  String get rateDialogRateNowButton => _text('Rate now', 'Jetzt bewerten');
  String get rateDialogRateLaterButton => _text('Later', 'Später');
  String get rateDialogDoNotRateButton => _text('No, thanks', 'Nein, danke');
  String get rateDialogMessage => _text(
    'Recommend this App to other students or leave a review on the PlayStore!',
    'Dann empfehle sie anderen Studenten weiter oder bewerte sie im PlayStore!',
  );
  String get rateDialogTitle =>
      _text('Do you like this app?', 'Gefällt Dir diese App?');
  String get dualisStoreCredentials =>
      _text('Save login data', 'Zugangsdaten speichern');
  String get onboardingFinishButton => _text('Finish', 'Fertig');
  String get onboardingNextButton => _text('Next', 'Weiter');
  String get onboardingSkipButton => _text('Skip', 'Überspringen');
  String get onboardingBackButton => _text('Back', 'Zurück');
  String get onboardingRaplaPageTitle => _text('Rapla url', 'Rapla Link');
  String get onboardingRaplaPageDescription => _text(
    'Here you can insert the url to the Rapla online schedule. Normally you get this link from the secretariat at the beginning of the semester.',
    'Hier kannst Du den Link zum Rapla Vorlesungsplan eingeben. Diesen bekommst Du üblicherweise am Anfang des Semesters aus dem Sekretariat.',
  );
  String get onboardingRaplaUrlInvalid =>
      _text('The url is invalid', 'Der Link ist nicht gültig');
  String get onboardingRaplaUrlHint => _text(
    'https://rapla.dhbw-stuttgart.de/rapla?key=7tfKQX7jOZcKnAU',
    'https://rapla.dhbw-stuttgart.de/rapla?key=7tfKQX7jOZcKnAU',
  );
  String get onboardingRaplaUrlPaste => _text('Paste', 'Einfügen');
  String get onboardingDualisPageDescription => _text(
    'Here you can insert the login credentials for Dualis to see your schedule and your grades from within the app. This step is optional and can be done later',
    'Hier kannst Du die Dualis Zugangsdaten eingeben um deine Noten in der App abzurufen. Dieser Schritt ist optional und kann auch zu einem späteren Zeitpunkt durchgeführt werden',
  );
  String get onboardingDualisPageTitle => _text('Dualis Login', 'Dualis Login');
  String get onboardingDualisTestButton => _text('Test', 'Testen');
  String get onboardingDualisWrongCredentials =>
      _text('Wrong password or username', 'Passwort oder Benutzername falsch');
  String get pageDateManagementTitle => _text('Dates', 'Termine');
  String get dateManagementCheckBoxPassedDates =>
      _text('Show passed', 'Vergangene');
  String get dateManagementCheckBoxFutureDates =>
      _text('Show future', 'Zukünftige');
  String get dateManagementDropDownYear => _text('Year', 'Jahrgang');
  String get dateManagementDropDownDatabase =>
      _text('Database', 'Termindatenbank');
  String get dialogOk => _text('Ok', 'Ok');
  String get dialogCancel => _text('Cancel', 'Cancel');
  String get scheduleEmptyStateSetUrl => _text('Configure', 'Konfigurieren');
  String get scheduleEmptyStateBannerMessage => _text(
    'Add a timetable to see your classes here.',
    'Füge einen Stundenplan hinzu, um deine Vorlesungen zu sehen.',
  );
  String get helpButtonTooltip => _text('Help', 'Hilfe');
  String get logoutButtonTooltip => _text('Logout', 'Abmelden');
  String get scheduleHelpDialogContent => _text(
    'Here you can view your schedule if you get it from Rapla or Dualis.\nNormally you get the url for Rapla at the beginning of the semester via email.',
    'Du kannst deinen Vorlesungsplan hier anzeigen lassen, falls Du ihn über Rapla oder Dualis bekommst.\nDen Link zum Rapla Vorlesungsplan bekommst Du üblicherweise zu Beginn deines Studiums per Email.',
  );
  String get scheduleHelpDialogTitle => _text('Schedule', 'Vorlesungsplan');
  String get dualisHelpDialogContent => _text(
    'With your Dualis credentials you can view the exam results and course results from within the app.\n\nIf you cannot login check your internet connection and login credentials',
    'Mit den Dualis Zugangsdaten kannst Du deine Prüfungsergebnisse und Kursnoten in der App ansehen.\n\nFalls Du dich nicht anmelden kannst, prüfe die Internetverbindung und Zugangsdaten.',
  );
  String get dualisHelpDialogTitle => _text('Dualis Login', 'Dualis Anmeldung');
  String get dateManagementHelpDialogContent => _text(
    'The dates page shows important Rapla events like exams, test weeks, and holidays. \nYou can switch to DHmine dates in Settings. DHmine is only available for DHBW Stuttgart.',
    'Auf der Termine-Seite siehst Du die wichtigsten anstehenden Termine und Ereignisse wie Klausuren, Klausurwochen und Feiertage. \nIn den Einstellungen kannst Du auf DHmine umschalten. DHmine ist nur für die DHBW Stuttgart verfügbar.',
  );
  String get dateManagementHelpDialogTitle => _text('Dates', 'Termine');
  String get dateManagementExportToCalendar =>
      _text('Export to calendar', 'In Kalender übertragen');
  String get dateManagementExportToCalendarConfirm =>
      _text('Export', 'Übertragen');
  String get dateManagementExportToCalendarDescription => _text(
    'Choose the calendar to export the dates to:',
    'Wähle den Kalender aus, in den die Termine übertragen werden sollen:',
  );
  String get dateManagementEmptyStateBannerMessage => _text(
    'Add a timetable to see exams and other important dates.',
    'Füge einen Stundenplan hinzu, um Prüfungen und andere wichtige Termine zu sehen.',
  );
  String get dateManagementRaplaEmpty => _text(
    'No Rapla events found for this period.',
    'Keine Rapla-Termine für diesen Zeitraum gefunden.',
  );
  String get dateManagementAgendaRangeConnector => _text('to', 'bis');
  String get dateManagementAgendaPast => _text('past', 'vergangen');
  String get scheduleQueryFailedMessage => _text(
    'Oops, something went wrong. It is possible that the schedule is incomplete. To ensure that you do not miss something, view the schedule in the browser.',
    'Ups, da ist etwas schief gelaufen. Möglicherweise wird nicht der gesamte Plan angezeigt. Schaue Dir daher den Plan im Browser an um sicher zu gehen, dass Du nichts verpasst.',
  );
  String get retry => _text('Retry', 'Erneut versuchen');
  String get noMoreEvents => _text('No more events', 'Keine weiteren Termine');
  String get scheduleQueryFailedOpenInBrowser =>
      _text('View in browser', 'Im Browser öffnen');
  String get onboardingScheduleSourceTitle =>
      _text('Schedule', 'Vorlesungsplan');
  String get onboardingScheduleSourceDescription => _text(
    'Where should the schedule be loaded from?',
    'Woher soll der Vorlesungsplan geladen werden?',
  );
  String get scheduleSourceTypeRapla => _text('Rapla', 'Rapla');
  String get scheduleSourceTypeDualis => _text('Dualis', 'Dualis');
  String get scheduleSourceTypeNone =>
      _text('No schedule', 'Keinen Vorlesungsplan');
  String get settingsUseDhMineDates =>
      _text('Use DHmine for dates', 'DHmine für Termine verwenden');
  String get onboardingDualisSourceDescription => _text(
    'To view the schedule from Dualis you have to log in using your account:',
    'Um den Vorlesungsplan aus Dualis anzuzeigen kannst Du hier deine Dualis Anmeldedaten eingeben:',
  );
  String get onboardingIcalPageDescription => _text(
    'Here you can insert the url to the iCal online calendar:',
    'Hier kannst Du den Link zum iCal online Kalender eingeben:',
  );
  String get onboardingIcalPageTitle => _text('iCal Calendar', 'iCal Kalender');
  String get onboardingIcalUrlHint => _text('URL', 'URL');
  String get scheduleSourceTypeIcal => _text('iCal Calendar', 'iCal Kalender');
  String get settingsPrettifySchedule =>
      _text('Improve schedule entries', 'Texte im Vorlesungsplan verschönern');
  String get widgetHelpDialogMessage => _text(
    'Place a widget on your home screen to get a quick view on your daily schedule.',
    'Platziere ein Widget auf deinen Startbildschirm um einen schnellen Blick auf deinen täglichen Vorlesungsplan zu bekommen.',
  );
  String get widgetHelpDialogTitle => _text('Did you know?', 'Schon gewusst?');
  String get exactAlarmPermissionTitle => _text(
    'Allow reliable reminders and widgets',
    'Zuverlässige Erinnerungen und Widgets erlauben',
  );
  String get exactAlarmPermissionMessage => _text(
    'To keep class reminders and schedule widgets working on time, allow exact alarms for DualMate.',
    'Damit Klassenerinnerungen und Stundenplan-Widgets pünktlich funktionieren, erlaube genaue Alarme für DualMate.',
  );
  String get exactAlarmPermissionAllow => _text('Allow', 'Erlauben');
  String get exactAlarmPermissionLater => _text('Later', 'Später');
  String get classReminderTooltipAdd =>
      _text('Add reminder', 'Erinnerung hinzufügen');
  String get classReminderTooltipEdit =>
      _text('Edit reminder', 'Erinnerung bearbeiten');
  String get classReminderSheetTitle =>
      _text('Class reminder', 'Klassenerinnerung');
  String get classReminderFiveMinutes =>
      _text('5 minutes before', '5 Minuten vorher');
  String get classReminderFifteenMinutes =>
      _text('15 minutes before', '15 Minuten vorher');
  String get classReminderThirtyMinutes =>
      _text('30 minutes before', '30 Minuten vorher');
  String get classReminderOneHour => _text('1 hour before', '1 Stunde vorher');
  String get classReminderCustom => _text('Custom', 'Benutzerdefiniert');
  String get classReminderCustomMinutes =>
      _text('Minutes before', 'Minuten vorher');
  String get classReminderThisOccurrence =>
      _text('This occurrence', 'Dieser Termin');
  String get classReminderEveryOccurrence =>
      _text('Every occurrence', 'Jeder Termin');
  String get classReminderMatchingTitle =>
      _text('Matches by class name', 'Abgleich nach Kursname');
  String get classReminderMatchingDescription => _text(
    'DualMate applies this reminder to future classes with the same displayed class name. If the class name changes, the reminder will no longer apply.',
    'Gilt für künftige Termine mit demselben Kursnamen. Wird er geändert, greift die Erinnerung nicht mehr.',
  );
  String get classReminderSave =>
      _text('Save reminder', 'Erinnerung speichern');
  String get classReminderRemove =>
      _text('Remove reminder', 'Erinnerung entfernen');
  String get classReminderPermissionTitle => _text(
    'Enable reliable reminders',
    'Zuverlässige Erinnerungen aktivieren',
  );
  String get classReminderPermissionMessage => _text(
    'DualMate needs notification and exact-alarm permission to deliver class reminders on time.',
    'DualMate benötigt die Benachrichtigungsberechtigung und die Berechtigung für genaue Alarme, um Klassenerinnerungen pünktlich zuzustellen.',
  );
  String get classReminderPermissionCancel => _text('Cancel', 'Abbrechen');
  String get classReminderPermissionOpenSettings =>
      _text('Open settings', 'Einstellungen öffnen');
  String get classReminderPausedTitle =>
      _text('Class reminders are paused', 'Klassenerinnerungen pausiert');
  String get classReminderPausedMessage => _text(
    'DualMate cannot deliver reminders reliably because a required permission is disabled.',
    'Aktiviere Benachrichtigungen und genaue Alarme, damit sie wieder funktionieren.',
  );
  String get classReminderFixPermissions =>
      _text('Fix permissions', 'Berechtigungen prüfen');
  String get classReminderMissedTitle => _text(
    'A class reminder may have been missed',
    'Eine Erinnerung wurde möglicherweise verpasst',
  );
  String get classReminderMissedMessage => _text(
    'Your phone may be restricting DualMate in the background. Allow unrestricted battery usage to improve reminder reliability.',
    'Dein Smartphone schränkt DualMate möglicherweise im Hintergrund ein. Erlaube eine uneingeschränkte Akkunutzung, damit Erinnerungen zuverlässiger funktionieren.',
  );
  String get classReminderBatterySettings =>
      _text('Battery settings', 'Akkueinstellungen');
  String get classReminderDismiss => _text('Dismiss', 'Schließen');
  String get examPending => _text('Pending', 'Ausstehend');
  String get examPassed => _text('Passed', 'Bestanden');
  String get examNotPassed => _text('Not passed', 'Nicht bestanden');
  String get settingsDeveloperTitle =>
      _text('Developer options', 'Entwickleroptionen');
  String get settingsDeveloperSubtitle => _text(
    'Tap to unlock debugging tools',
    'Tippen, um Debug-Tools zu aktivieren',
  );
  String get settingsPerformanceOverlay =>
      _text('Show performance overlay', 'Performance-Overlay anzeigen');
  String get settingsDeveloperReplayOnboarding =>
      _text('Replay onboarding', 'Onboarding wiederholen');
  String get selectThemeDialogTitle =>
      _text('Select theme', 'Design auswählen');
  String get selectThemeLight => _text('Light', 'Hell');
  String get selectThemeDark => _text('Dark', 'Dunkel');
  String get selectThemeSystem => _text('System theme', 'Systemeinstellungen');
  String get filterTitle => _text('Filter', 'Filter');
  String get canteenFilterAll => _text('All', 'Alle');
  String get canteenFilterNoPork => _text('No pork', 'Ohne Schwein');
  String get canteenFilterVegetarian => _text('Vegetarian', 'Vegetarisch');
  String get canteenFilterVegan => _text('Vegan', 'Vegan');
  String get canteenNoMenuToday => _text(
    'No menu available for this day',
    'Kein Speiseplan für diesen Tag verfügbar',
  );
  String get canteenLoadError => _text(
    'Could not load the canteen menu',
    'Speiseplan konnte nicht geladen werden',
  );
  String get canteenCategoryWahlessen => _text('Choice %0', 'Wahlessen %0');
  String get lastUpdatedLabel =>
      _text('Last updated %0', 'Zuletzt aktualisiert %0');
  String get canteenHelpDialogTitle => _text('Canteen Menu', 'Mensaspeiseplan');
  String get canteenHelpDialogContent => _text(
    'View the daily menu for the selected canteen.',
    'Zeigt den täglichen Speiseplan der ausgewählten Mensa.',
  );
  String get onboardingCanteenLocationTitle => _text('Canteen', 'Mensa');
  String get onboardingCanteenLocationDescription => _text(
    'Select the exact canteen that should be used in the app.',
    'Wähle die genaue Mensa aus, die in der App verwendet werden soll.',
  );
  String get onboardingCanteenLocationRequired => _text(
    'This selection is required and can be changed later in Settings.',
    'Diese Auswahl ist erforderlich und kann später in den Einstellungen geändert werden.',
  );
  String get settingsCanteenTitle => _text('Canteen', 'Mensa');
  String get settingsSetupCanteenLocation =>
      _text('Select canteen', 'Mensa auswählen');
  String get canteenPoweredByDhbwApp =>
      _text('powered by dhbw.app', 'bereitgestellt von dhbw.app');
  String get timetableRenameKeptSingle =>
      _text('Kept "{title}" (renamed)', '„{title}“ behalten (umbenannt)');
  String get timetableRenameKeptMultiple => _text(
    'Kept {count} renamed events',
    '{count} umbenannte Termine behalten',
  );
  String get timetableRenameReviewTitle =>
      _text('Possible renamed event', 'Möglicherweise umbenannter Termin');
  String get timetableRenameReviewTitleMultiple => _text(
    '{count} possible renamed events',
    '{count} möglicherweise umbenannte Termine',
  );
  String get timetableRenameReviewMessage => _text(
    '"{oldTitle}" disappeared. Show "{newTitle}" ({time}) instead?',
    '„{oldTitle}“ ist nicht mehr im Plan. Stattdessen „{newTitle}“ ({time}) anzeigen?',
  );
  String get timetableRenameReviewShow => _text('Show', 'Anzeigen');
  String get timetableRenameReviewIgnore => _text('Ignore', 'Ignorieren');
  String get timetableRenameReviewToggleHandle =>
      _text('Toggle rename suggestions', 'Umbenennungsvorschläge umschalten');
  String get timetableModuleNotInSchedule =>
      _text('Not in current schedule', 'Nicht im aktuellen Plan');
}

class LocalizationDelegate extends LocalizationsDelegate<L> {
  const LocalizationDelegate();

  @override
  bool isSupported(Locale locale) => ['de', 'en'].contains(locale.languageCode);

  @override
  Future<L> load(Locale locale) => SynchronousFuture<L>(L(locale));

  @override
  bool shouldReload(LocalizationDelegate old) => false;
}
