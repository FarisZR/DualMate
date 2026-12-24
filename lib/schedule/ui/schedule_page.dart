import 'dart:async';

import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/text_styles.dart';
import 'package:dualmate/common/logging/performance_telemetry.dart';
import 'package:dualmate/schedule/reminders/class_reminder_controller.dart';
import 'package:dualmate/schedule/ui/viewmodels/schedule_view_model.dart';
import 'package:dualmate/schedule/ui/viewmodels/weekly_schedule_view_model.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/weekly_schedule_page.dart';
import 'package:dualmate/schedule/ui/widgets/class_reminder_paused_notice.dart';
import 'package:dualmate/schedule/ui/widgets/schedule_empty_state.dart';
import 'package:dualmate/common/ui/expressive_loading_indicator.dart';
import 'package:dualmate/ui/navigation/main_bar_scope.dart';
import 'package:dualmate/ui/navigation/section_visibility.dart';
import 'package:flutter/material.dart';
import 'package:kiwi/kiwi.dart';
import 'package:provider/provider.dart';

class SchedulePage extends StatefulWidget {
  static WeeklyScheduleViewModel? _sharedWeeklyScheduleViewModel;

  static void resetSharedState() {
    _sharedWeeklyScheduleViewModel?.dispose();
    _sharedWeeklyScheduleViewModel = null;
  }

  static WeeklyScheduleViewModel _ensureSharedWeeklyScheduleViewModel() {
    return _sharedWeeklyScheduleViewModel ??= WeeklyScheduleViewModel(
      KiwiContainer().resolve(),
      KiwiContainer().resolve(),
    );
  }

  static Future<void> prepareForActivation() {
    return _ensureSharedWeeklyScheduleViewModel().prepareCachedSchedule();
  }

  @override
  _SchedulePageState createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  static const Duration _weeklyInitDelay = Duration(milliseconds: 520);

  WeeklyScheduleViewModel get weeklyScheduleViewModel =>
      SchedulePage._ensureSharedWeeklyScheduleViewModel();

  Timer? _weeklyInitTimer;
  bool? _sectionVisible;
  bool _scheduleSourceInitialized = false;
  bool _weeklyInitializationStarted = false;
  bool _deferredWorkSyncScheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      PerformanceTelemetry.instance.markNavEvent(name: "schedule.entry");
    });
  }

  @override
  void dispose() {
    _cancelWeeklyInitTimer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<WeeklyScheduleViewModel>.value(
      value: weeklyScheduleViewModel,
      child: Builder(
        builder: (context) {
          final viewModel = Provider.of<ScheduleViewModel>(context);
          final weeklyViewModel = Provider.of<WeeklyScheduleViewModel>(context);
          final hasCachedSchedule = weeklyViewModel.weekSchedule != null;
          final hasScheduleLoadFailure =
              weeklyViewModel.updateFailed || weeklyViewModel.initializeFailed;

          final setupPending =
              viewModel.isInitializingScheduleSource ||
              !viewModel.didAttemptSetup;
          if (!viewModel.didSetupProperly && !setupPending) {
            return _withTitleBar(
              context,
              ScheduleEmptyState(
                unusableTimetable: viewModel.hasUnusableTimetable,
              ),
            );
          }
          if (!hasCachedSchedule &&
              (!viewModel.didSetupProperly || !hasScheduleLoadFailure)) {
            return _withTitleBar(
              context,
              const Center(child: ExpressiveLoadingIndicator()),
            );
          }

          const weeklyPage = WeeklySchedulePage();

          return _withReminderState(weeklyPage);
        },
      ),
    );
  }

  Widget _withTitleBar(BuildContext context, Widget child) {
    final bar = MainBarScope.maybeOf(context);
    if (bar == null) return child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppBar(
          automaticallyImplyLeading: false,
          title: Text(
            L.of(context).screenScheduleTitle,
            style: sectionTitleStyle(context),
          ),
          actions: bar.actions,
        ),
        Expanded(child: child),
      ],
    );
  }

  Widget _withReminderState(Widget child) {
    final container = KiwiContainer();
    if (!container.isRegistered<ClassReminderController>()) return child;
    final controller = container.resolve<ClassReminderController>();
    // Also behind the status bar.
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: ClassReminderPauseAwareContent(
        controller: controller,
        child: child,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = SectionVisibility.of(context);
    if (_sectionVisible == visible) return;
    _sectionVisible = visible;
    _scheduleDeferredWorkSync();
  }

  void _scheduleDeferredWorkSync() {
    if (_deferredWorkSyncScheduled) return;
    _deferredWorkSyncScheduled = true;
    // Fixture setup can notify provider listeners synchronously. Dependency
    // changes also run during construction, so start only after this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _deferredWorkSyncScheduled = false;
      if (mounted) _syncDeferredWorkWithVisibility();
    });
  }

  void _syncDeferredWorkWithVisibility() {
    if (!mounted) return;
    weeklyScheduleViewModel.setScheduleVisible(_isScheduleSectionVisible);
    if (!_isScheduleSectionVisible) {
      _cancelWeeklyInitTimer();
      return;
    }

    _initializeScheduleSourceIfNeeded();
    _scheduleDeferredWeeklyInitialization();
  }

  void _cancelWeeklyInitTimer() {
    _weeklyInitTimer?.cancel();
    _weeklyInitTimer = null;
  }

  bool get _isScheduleSectionVisible => _sectionVisible ?? true;

  void _initializeScheduleSourceIfNeeded() {
    if (_scheduleSourceInitialized) return;
    _scheduleSourceInitialized = true;
    final scheduleViewModel = Provider.of<ScheduleViewModel>(
      context,
      listen: false,
    );
    scheduleViewModel.initialize();
  }

  void _scheduleDeferredWeeklyInitialization() {
    if (_weeklyInitializationStarted || _weeklyInitTimer != null) {
      return;
    }
    _weeklyInitTimer = Timer(_weeklyInitDelay, () {
      _weeklyInitTimer = null;
      if (!mounted || !_isScheduleSectionVisible) {
        return;
      }
      // A looping loading indicator can keep the scheduler busy indefinitely.
      _weeklyInitializationStarted = true;
      unawaited(weeklyScheduleViewModel.initialize());
    });
  }
}

class ClassReminderPauseAwareContent extends StatelessWidget {
  final ClassReminderController controller;
  final Widget child;

  const ClassReminderPauseAwareContent({
    super.key,
    required this.controller,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, schedule) {
        final Widget? notice;
        if (controller.remindersPaused) {
          notice = ClassReminderPausedNotice(
            onFixPermissions: controller.openReliablePermissionSettings,
          );
        } else if (controller.hasLikelyMissedReminder) {
          notice = ClassReminderLikelyMissedNotice(
            onOpenBatterySettings:
                controller.openBatterySettingsForMissedReminder,
            onDismiss: controller.dismissLikelyMissedReminder,
          );
        } else {
          notice = null;
        }
        return SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: notice == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: notice,
                      ),
              ),
              Expanded(child: schedule!),
            ],
          ),
        );
      },
    );
  }
}
