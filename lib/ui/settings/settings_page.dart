import 'package:dualmate/canteen/business/canteen_location_service.dart';
import 'package:dualmate/canteen/ui/widgets/select_canteen_location_dialog.dart';
import 'package:dualmate/common/application_constants.dart';
import 'package:dualmate/common/appstart/notification_settings_state.dart';
import 'package:dualmate/common/background/task_callback.dart';
import 'package:dualmate/common/background/work_scheduler_service.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/notification_api.dart';
import 'package:dualmate/common/ui/viewmodels/root_view_model.dart';
import 'package:dualmate/common/ui/widgets/grouped_list.dart';
import 'package:dualmate/ui/settings/about_sheet.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/ui/notification/next_day_information_notification.dart';
import 'package:dualmate/schedule/ui/schedule_page.dart';
import 'package:dualmate/ui/settings/select_theme_dialog.dart';
import 'package:dualmate/ui/settings/viewmodels/settings_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:kiwi/kiwi.dart';
import 'package:property_change_notifier/property_change_notifier.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsPage extends StatefulWidget {
  @override
  _SettingsPageState createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final NotificationSettingsState _notificationSettingsState;
  late final SettingsViewModel settingsViewModel;

  @override
  void initState() {
    super.initState();
    _notificationSettingsState = _resolveNotificationSettingsState();
    settingsViewModel = SettingsViewModel(
      KiwiContainer().resolve(),
      KiwiContainer().resolve(),
      _resolveNextDayInformationNotificationOrNull(),
      _resolveNotificationApiOrNull(),
    );
    _syncNotificationDependencies();
    _notificationSettingsState.addListener(
      _handleNotificationSettingsStateChanged,
    );
  }

  void _handleNotificationSettingsStateChanged() {
    _syncNotificationDependencies();
    if (mounted) {
      setState(() {});
    }
  }

  void _syncNotificationDependencies() {
    if (!_notificationSettingsState.isReady) return;

    final nextDayTask = _resolveNextDayInformationNotificationOrNull();
    final notificationApi = _resolveNotificationApiOrNull();
    if (nextDayTask == null || notificationApi == null) return;

    settingsViewModel.attachNotificationDependencies(
      nextDayInformationNotification: nextDayTask,
      notificationApi: notificationApi,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return Scaffold(
      body: PropertyChangeProvider<SettingsViewModel, String>(
        value: settingsViewModel,
        child: CustomScrollView(
          slivers: [
            SliverAppBar.large(
              pinned: true,
              title: Text(
                l.settingsPageTitle,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            SliverSafeArea(
              top: false,
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 680),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        buildScheduleSourceSettings(context),
                        buildCanteenSettings(context),
                        buildDesignSettings(context),
                        if (kDebugMode) buildDeveloperSettings(context),
                        buildNotificationSettings(context),
                        GroupedList(
                          title: l.settingsAboutTitle,
                          children: [
                            ListTile(
                              leading: const Icon(Icons.info_outline_rounded),
                              title: Text(l.settingsAbout),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () => showAboutSheet(context),
                            ),
                            ListTile(
                              leading: const Icon(Icons.code_rounded),
                              title: Text(l.settingsViewSourceCode),
                              trailing: const Icon(Icons.open_in_new_rounded),
                              onTap: () => launchUrl(
                                Uri.parse(ApplicationSourceCodeUrl),
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                          child: Text(
                            l.disclaimer,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildScheduleSourceSettings(BuildContext context) {
    return GroupedList(
      title: L.of(context).settingsScheduleSourceTitle,
      children: [
        PropertyChangeConsumer<SettingsViewModel, String>(
          properties: const ["useDhMineForDates"],
          builder:
              (
                BuildContext context,
                SettingsViewModel? model,
                Set<String>? properties,
              ) {
                if (model == null) return Container();
                return SwitchListTile(
                  secondary: const Icon(Icons.event_note_rounded),
                  title: Text(L.of(context).settingsUseDhMineDates),
                  onChanged: model.setUseDhMineForDates,
                  value: model.useDhMineForDates,
                );
              },
        ),
        PropertyChangeConsumer<SettingsViewModel, String>(
          properties: const ["prettifySchedule"],
          builder:
              (
                BuildContext context,
                SettingsViewModel? model,
                Set<String>? properties,
              ) {
                if (model == null) return Container();
                return SwitchListTile(
                  secondary: const Icon(Icons.auto_fix_high_rounded),
                  title: Text(L.of(context).settingsPrettifySchedule),
                  onChanged: model.setPrettifySchedule,
                  value: model.prettifySchedule,
                );
              },
        ),
      ],
    );
  }

  Widget buildCanteenSettings(BuildContext context) {
    return GroupedList(
      title: L.of(context).settingsCanteenTitle,
      children: [
        PropertyChangeConsumer<SettingsViewModel, String>(
          properties: const ['selectedCanteenLocation'],
          builder:
              (
                BuildContext context,
                SettingsViewModel? model,
                Set<String>? properties,
              ) {
                if (model == null) return Container();
                final location = model.selectedCanteenLocation;
                return ListTile(
                  leading: const Icon(Icons.restaurant_rounded),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  title: Text(L.of(context).settingsSetupCanteenLocation),
                  subtitle: Text(
                    location.subtitle == null
                        ? location.name
                        : '${location.name} - ${location.subtitle}',
                  ),
                  onTap: () async {
                    await SelectCanteenLocationDialog(
                      KiwiContainer().resolve<CanteenLocationService>(),
                    ).show(context);
                    await model.reloadSelectedCanteenLocation();
                  },
                );
              },
        ),
      ],
    );
  }

  Widget buildNotificationSettings(BuildContext context) {
    final service = _resolveWorkSchedulerServiceOrNull();
    final controlsReady =
        _notificationSettingsState.isReady &&
        settingsViewModel.notificationControlsReady &&
        service?.isSchedulingAvailable() == true;

    Widget? statusIndicator;
    switch (_notificationSettingsState.status) {
      case NotificationSettingsStatus.loading:
        statusIndicator = Semantics(
          label: L.of(context).settingsNotificationsLoading,
          child: const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      case NotificationSettingsStatus.failed:
      case NotificationSettingsStatus.unavailable:
        statusIndicator = Tooltip(
          message: L.of(context).settingsNotificationsUnavailable,
          child: const Icon(Icons.error_outline, size: 18),
        );
      case NotificationSettingsStatus.ready:
        statusIndicator = null;
    }

    return GroupedList(
      title: L.of(context).settingsNotificationsTitle,
      trailing: statusIndicator,
      children: [
        PropertyChangeConsumer<SettingsViewModel, String>(
          properties: const ["notifyAboutNextDay", "notificationControlsReady"],
          builder:
              (
                BuildContext context,
                SettingsViewModel? model,
                Set<String>? properties,
              ) {
                if (model == null) return Container();
                return SwitchListTile(
                  secondary: const Icon(Icons.bedtime_outlined),
                  title: Text(L.of(context).settingsNotificationsNextDay),
                  onChanged: controlsReady ? model.setNotifyAboutNextDay : null,
                  value: model.notifyAboutNextDay,
                );
              },
        ),
        PropertyChangeConsumer<SettingsViewModel, String>(
          properties: const [
            "notifyAboutScheduleChanges",
            "notificationControlsReady",
          ],
          builder:
              (
                BuildContext context,
                SettingsViewModel? model,
                Set<String>? properties,
              ) {
                if (model == null) return Container();
                return SwitchListTile(
                  secondary: const Icon(Icons.edit_calendar_outlined),
                  title: Text(
                    L.of(context).settingsNotificationsScheduleChange,
                  ),
                  onChanged: controlsReady
                      ? model.setNotifyAboutScheduleChanges
                      : null,
                  value: model.notifyAboutScheduleChanges,
                );
              },
        ),
      ],
    );
  }

  Widget buildDesignSettings(BuildContext context) {
    return GroupedList(
      title: L.of(context).settingsDesign,
      children: [
        PropertyChangeConsumer<RootViewModel, String>(
          properties: const ["appTheme"],
          builder:
              (
                BuildContext context,
                RootViewModel? model,
                Set<String>? properties,
              ) {
                if (model == null) return Container();
                return ListTile(
                  leading: const Icon(Icons.contrast_rounded),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  title: Text(L.of(context).settingsColorMode),
                  onTap: () => showThemePicker(context, model),
                  subtitle: Text(themeLabel(L.of(context), model.appTheme)),
                );
              },
        ),
      ],
    );
  }

  Widget buildDeveloperSettings(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: PropertyChangeConsumer<SettingsViewModel, String>(
        properties: const ["developerOptions", "showPerformanceOverlay"],
        builder:
            (
              BuildContext context,
              SettingsViewModel? model,
              Set<String>? properties,
            ) {
              if (model == null || !model.isDeveloperOptionsEnabled) {
                return GroupedList(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.developer_mode_rounded),
                      title: Text(L.of(context).settingsDeveloperTitle),
                      subtitle: Text(L.of(context).settingsDeveloperSubtitle),
                      onTap: model?.incrementDeveloperTapCount,
                    ),
                  ],
                );
              }

              return GroupedList(
                title: L.of(context).settingsDeveloperTitle,
                children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.speed_rounded),
                    title: Text(L.of(context).settingsPerformanceOverlay),
                    onChanged: model.setShowPerformanceOverlay,
                    value: model.showPerformanceOverlay,
                  ),
                  ListTile(
                    title: Text(
                      L.of(context).settingsDeveloperReplayOnboarding,
                    ),
                    onTap: () async {
                      final scheduleSourceProvider =
                          _resolveOptional<ScheduleSourceProvider>();
                      if (scheduleSourceProvider != null) {
                        await scheduleSourceProvider.clearScheduleCache();
                      }
                      SchedulePage.resetSharedState();
                      final preferencesProvider = KiwiContainer()
                          .resolve<PreferencesProvider>();
                      await preferencesProvider.setIsFirstStart(true);
                      if (!mounted) return;
                      Navigator.of(
                        context,
                      ).pushNamedAndRemoveUntil("onboarding", (route) => false);
                    },
                  ),
                ],
              );
            },
      ),
    );
  }

  @override
  void dispose() {
    _notificationSettingsState.removeListener(
      _handleNotificationSettingsStateChanged,
    );
    settingsViewModel.dispose();
    super.dispose();
  }
}

NotificationSettingsState _resolveNotificationSettingsState() {
  final existing = _resolveOptional<NotificationSettingsState>();
  if (existing != null) return existing;

  final notificationApi = _resolveNotificationApiOrNull();
  final nextDayTask = _resolveNextDayInformationNotificationOrNull();
  final scheduler = _resolveWorkSchedulerServiceOrNull();

  var initialStatus = NotificationSettingsStatus.loading;
  if (notificationApi != null && nextDayTask != null && scheduler != null) {
    initialStatus = scheduler.isSchedulingAvailable()
        ? NotificationSettingsStatus.ready
        : NotificationSettingsStatus.unavailable;
  }

  final state = NotificationSettingsState(initialStatus: initialStatus);
  KiwiContainer().registerInstance(state);
  return state;
}

TaskCallback? _resolveNextDayInformationNotificationOrNull() {
  return _resolveOptional<TaskCallback>(NextDayInformationNotification.name);
}

NotificationApi? _resolveNotificationApiOrNull() {
  return _resolveOptional<NotificationApi>();
}

WorkSchedulerService? _resolveWorkSchedulerServiceOrNull() {
  return _resolveOptional<WorkSchedulerService>();
}

T? _resolveOptional<T>([String? name]) {
  final container = KiwiContainer();
  if (!container.isRegistered<T>(name: name)) {
    return null;
  }
  try {
    return container.resolve<T>(name);
  } on NotRegisteredKiwiError {
    return null;
  }
}
