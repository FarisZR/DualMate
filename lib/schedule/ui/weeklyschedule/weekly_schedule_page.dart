import 'dart:async';
import 'dart:math';
import 'dart:developer' as developer;

import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/colors.dart';
import 'package:dualmate/common/ui/widgets/error_display.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/common/util/widget_navigation_payload.dart';
import 'package:dualmate/native/widget/widget_helper.dart';
import 'package:dualmate/schedule/model/pending_timetable_rename.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/reminders/class_reminder_controller.dart';
import 'package:dualmate/schedule/ui/viewmodels/weekly_schedule_view_model.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/schedule_entry_detail_bottom_sheet.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/timetable_rename_review_sheet.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_render_data.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:kiwi/kiwi.dart';
import 'package:property_change_notifier/property_change_notifier.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

class WeeklySchedulePage extends StatefulWidget {
  const WeeklySchedulePage({super.key});

  @override
  State<WeeklySchedulePage> createState() => _WeeklySchedulePageState();
}

class _WeeklySchedulePageState extends State<WeeklySchedulePage>
    with WidgetsBindingObserver {
  static const int _initialPageIndex = 10000;
  static const int _daysPerWeek = 7;
  static const Duration _currentWeekButtonFadeDuration = Duration(
    milliseconds: 180,
  );
  static final Map<String, _WeeklyHeaderDateFormatters>
  _headerFormattersByLocale = <String, _WeeklyHeaderDateFormatters>{};

  late final PageController _weekPageController;
  late WeeklyScheduleViewModel viewModel;
  ClassReminderController? _reminderController;
  ScaffoldMessengerState? _queryFailureMessenger;
  bool _hasQueryFailureSnackBar = false;

  bool _isApplyingWidgetPayload = false;
  bool _pagerInitialized = false;
  bool _didBindViewModel = false;
  bool _isPagerScrolling = false;
  bool _hadPendingRenames = false;
  late DateTime _anchorWeekStart;
  int _currentPageIndex = _initialPageIndex;
  int _weekOpenRequestId = 0;
  ScheduleViewport? _lockedViewport;
  final Map<String, _CachedWeekPageData> _weekPageDataCache =
      <String, _CachedWeekPageData>{};

  @override
  void initState() {
    super.initState();
    _weekPageController = PageController(initialPage: _initialPageIndex);
    final container = KiwiContainer();
    if (container.isRegistered<ClassReminderController>()) {
      _reminderController = container.resolve<ClassReminderController>();
    }
    WidgetsBinding.instance.addObserver(this);
    WidgetNavigationPayloadStore.instance.addListener(_handleWidgetPayload);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _handleWidgetPayload();
    });
  }

  @override
  void dispose() {
    if (_didBindViewModel) {
      viewModel.setAutoKeptRenamesCallback(null);
    }
    WidgetsBinding.instance.removeObserver(this);
    WidgetNavigationPayloadStore.instance.removeListener(_handleWidgetPayload);
    if (_didBindViewModel) viewModel.setQueryFailureCallback(null);
    if (_hasQueryFailureSnackBar) {
      final messenger = _queryFailureMessenger;
      _hasQueryFailureSnackBar = false;
      _queryFailureMessenger = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (messenger != null && messenger.mounted) {
          messenger.removeCurrentSnackBar();
        }
      });
    }
    _weekPageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    final model = Provider.of<WeeklyScheduleViewModel>(context, listen: false);
    switch (state) {
      case AppLifecycleState.resumed:
        model.setAppInForeground(true);
        unawaited(model.refreshWidgetRangeInBackground());
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        model.setAppInForeground(false);
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _onQueryFailureChanged(DateTime? weekStart, String? url) {
    if (_hasQueryFailureSnackBar &&
        (_queryFailureMessenger?.mounted ?? false)) {
      _queryFailureMessenger!.removeCurrentSnackBar();
    }
    _hasQueryFailureSnackBar = false;
    _queryFailureMessenger = null;
    if (!mounted || weekStart == null) return;
    final strings = L.of(context);
    final browserUrl = _browserUrlFor(url);
    final messenger = ScaffoldMessenger.of(context);
    final controller = messenger.showSnackBar(
      SnackBar(
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              browserUrl == null
                  ? strings.scheduleQueryIncompleteMessage
                  : strings.scheduleQueryFailedMessage,
            ),
            if (browserUrl != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  child: Text(strings.scheduleQueryFailedOpenInBrowser),
                  onPressed: () {
                    if (!mounted || viewModel.currentDateStart != weekStart) {
                      return;
                    }
                    unawaited(
                      launchUrl(
                        browserUrl,
                        mode: LaunchMode.externalApplication,
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
        action: SnackBarAction(
          label: strings.scheduleRetry,
          onPressed: () {
            if (mounted && viewModel.currentDateStart == weekStart) {
              unawaited(viewModel.retryVisibleWeek());
            }
          },
        ),
        duration: const Duration(seconds: 15),
        persist: false,
      ),
    );
    _queryFailureMessenger = messenger;
    _hasQueryFailureSnackBar = true;
    unawaited(
      controller.closed.then((_) {
        if (_queryFailureMessenger == messenger) {
          _hasQueryFailureSnackBar = false;
          _queryFailureMessenger = null;
        }
      }),
    );
  }

  Uri? _browserUrlFor(String? url) {
    if (url == null) return null;
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.isEmpty) return null;
    return uri.scheme == 'http' || uri.scheme == 'https' ? uri : null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didBindViewModel) return;

    viewModel = Provider.of<WeeklyScheduleViewModel>(context, listen: false);
    viewModel.ensureUpdateNowTimerRunning();
    viewModel.setQueryFailureCallback(_onQueryFailureChanged);
    viewModel.setAutoKeptRenamesCallback(_handleAutoKeptRenames);
    _ensurePagerInitialized();
    _didBindViewModel = true;
  }

  void _previousWeek() {
    unawaited(_animateToPage(_currentPageIndex - 1));
  }

  void _nextWeek() {
    unawaited(_animateToPage(_currentPageIndex + 1));
  }

  void _goToToday() {
    if (!_pagerInitialized) {
      _ensurePagerInitialized();
    }

    final todayWeekStart = _normalizeWeekStart(viewModel.now);
    final targetPage = _pageIndexForWeek(todayWeekStart);
    final pageDelta = (targetPage - _currentPageIndex).abs();

    if (targetPage == _currentPageIndex) {
      unawaited(_openVisibleWeek(todayWeekStart));
      return;
    }

    if (pageDelta <= 4) {
      unawaited(_animateToPage(targetPage));
      return;
    }

    if (_weekPageController.hasClients) {
      _weekPageController.jumpToPage(targetPage);
    }
    _currentPageIndex = targetPage;
    unawaited(_openVisibleWeek(todayWeekStart));
  }

  bool _shouldShowCurrentWeekButton(WeeklyScheduleViewModel model) {
    if (!_pagerInitialized) {
      return false;
    }
    final currentWeekStart = _normalizeWeekStart(model.currentDateStart);
    final todayWeekStart = _normalizeWeekStart(model.now);
    return !isAtSameDay(currentWeekStart, todayWeekStart);
  }

  Future<void> _animateToPage(int pageIndex) async {
    if (!_weekPageController.hasClients) return;
    await _weekPageController.animateToPage(
      pageIndex,
      duration: const Duration(milliseconds: 300),
      curve: Curves.fastOutSlowIn,
    );
  }

  Future<void> _onScheduleEntryTap(
    BuildContext context,
    ScheduleEntry entry,
  ) async {
    await showModalBottomSheet<bool>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      clipBehavior: Clip.antiAlias,
      builder: (_) => ScheduleEntryDetailBottomSheet(
        scheduleEntry: entry,
        onHideClass: () => _setClassHidden(entry, hidden: true),
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.0)),
      ),
    );
  }

  Future<bool> _setClassHidden(
    ScheduleEntry entry, {
    required bool hidden,
  }) async {
    try {
      final changed = await viewModel.scheduleSourceProvider.setModuleIncluded(
        entry,
        !hidden,
      );
      if (!changed) return false;
    } catch (error, trace) {
      developer.log(
        'Failed to update module visibility',
        name: 'weekly_schedule_page',
        error: error,
        stackTrace: trace,
      );
      if (!hidden && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L.of(context).timetableSaveError)),
        );
      }
      return false;
    }

    _requestWidgetRefresh();
    if (hidden && mounted) {
      _showClassHiddenSnackBar(entry);
    } else {
      unawaited(_reconcileRemindersAfterVisibilityChange());
    }
    return true;
  }

  void _requestWidgetRefresh() {
    unawaited(
      _runVisibilitySync('widgets', () async {
        final container = KiwiContainer();
        if (container.isRegistered<WidgetHelper>()) {
          await container.resolve<WidgetHelper>().requestWidgetRefresh();
        }
      }),
    );
  }

  Future<void> _reconcileRemindersAfterVisibilityChange() =>
      _runVisibilitySync('reminders', () async {
        final reminders = _reminderController;
        if (reminders == null) return;
        await reminders.waitForSourceChange();
        await reminders.reconcileUpcoming(waitForCompletion: true);
      });

  Future<void> _runVisibilitySync(
    String target,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (error, trace) {
      developer.log(
        'Failed to sync $target after visibility change',
        name: 'weekly_schedule_page',
        error: error,
        stackTrace: trace,
      );
    }
  }

  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> _showUndoSnackBar(
    String message,
    VoidCallback onUndo, {
    double? width,
    Duration duration = const Duration(seconds: 4),
  }) {
    final theme = Theme.of(context);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    return messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: width,
        duration: duration,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Text(message),
        action: SnackBarAction(
          label: L.of(context).scheduleEntryDetailUndo,
          textColor: theme.brightness == Brightness.dark
              ? theme.colorScheme.onSurface
              : ColorPalettes.main[700],
          onPressed: onUndo,
        ),
      ),
    );
  }

  void _showClassHiddenSnackBar(ScheduleEntry entry) {
    final controller = _showUndoSnackBar(
      L.of(context).scheduleEntryDetailClassHidden.replaceAll(
        '{className}',
        entry.title,
      ),
      () => unawaited(_setClassHidden(entry, hidden: false)),
    );
    unawaited(
      controller.closed.then((reason) {
        if (reason != SnackBarClosedReason.action) {
          unawaited(_reconcileRemindersAfterVisibilityChange());
        }
      }),
    );
  }

  void _handleAutoKeptRenames(List<AutoAppliedTimetableRename> renames) {
    if (!mounted || renames.isEmpty || viewModel.pendingRenames.isNotEmpty) {
      return;
    }
    final strings = L.of(context);
    final message = renames.length == 1
        ? strings.timetableRenameKeptSingle.replaceAll(
            '{title}',
            renames.single.newTitle,
          )
        : strings.timetableRenameKeptMultiple.replaceAll(
            '{count}',
            '${renames.length}',
          );
    _showUndoSnackBar(
      message,
      () => unawaited(
        _runRenameAction(
          'undo auto-kept rename',
          () => viewModel.scheduleProvider.revertAutoKeptRenames(renames),
          sync: true,
        ),
      ),
      width: MediaQuery.sizeOf(context).width >= 600 ? 480 : null,
      duration: const Duration(seconds: 6),
    );
  }

  Future<void> _runRenameAction(
    String label,
    Future<void> Function() action, {
    bool sync = false,
  }) async {
    try {
      await action();
      if (sync) {
        _requestWidgetRefresh();
        unawaited(_reconcileRemindersAfterVisibilityChange());
      }
    } catch (error, trace) {
      developer.log(
        'Failed to $label',
        name: 'weekly_schedule_page',
        error: error,
        stackTrace: trace,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L.of(context).timetableSaveError)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    viewModel = Provider.of<WeeklyScheduleViewModel>(context, listen: false);

    return PropertyChangeProvider<WeeklyScheduleViewModel, String>(
      value: viewModel,
      child: RefreshIndicator(
        onRefresh: () => viewModel.refreshVisibleWeek(),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              key: const ValueKey<String>(
                'weekly_schedule_refresh_scroll_view',
              ),
              physics: const AlwaysScrollableScrollPhysics(),
              child: SizedBox(
                height: constraints.maxHeight,
                child: Stack(
                  fit: StackFit.passthrough,
                  children: <Widget>[
                    Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        PropertyChangeConsumer<WeeklyScheduleViewModel, String>(
                          properties: const [
                            'weekSchedule',
                            'visibleWeek',
                            'now',
                          ],
                          builder:
                              (
                                BuildContext context,
                                WeeklyScheduleViewModel? model,
                                Set<String>? properties,
                              ) {
                                if (model == null) {
                                  return const SizedBox.shrink();
                                }
                                _schedulePagerSyncWithModel(model);
                                return _buildNavigationHeader(context, model);
                              },
                        ),
                        PropertyChangeConsumer<WeeklyScheduleViewModel, String>(
                          properties: const [
                            WeeklyScheduleViewModel.visibleWeekNoticeProperty,
                            'isUpdating',
                          ],
                          builder:
                              (
                                BuildContext context,
                                WeeklyScheduleViewModel? model,
                                Set<String>? properties,
                              ) {
                                final show =
                                    model?.visibleWeekIncomplete ?? false;
                                return AnimatedSize(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOutCubic,
                                  child: show
                                      ? _WeekIncompleteBanner(
                                          isRetrying: model!.isUpdating,
                                          onRetry: model.retryVisibleWeek,
                                        )
                                      : const SizedBox(width: double.infinity),
                                );
                              },
                        ),
                        Expanded(
                          child: Stack(
                            children: <Widget>[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                                child:
                                    PropertyChangeConsumer<
                                      WeeklyScheduleViewModel,
                                      String
                                    >(
                                      properties: const ['weekSchedule', 'now'],
                                      builder:
                                          (
                                            BuildContext context,
                                            WeeklyScheduleViewModel? model,
                                            Set<String>? properties,
                                          ) {
                                            if (model == null) {
                                              return const SizedBox.shrink();
                                            }
                                            return _buildAnimatedScheduleViewport(
                                              context,
                                              model,
                                            );
                                          },
                                    ),
                              ),
                              PropertyChangeConsumer<
                                WeeklyScheduleViewModel,
                                String
                              >(
                                properties: const [
                                  WeeklyScheduleViewModel
                                      .visibleWeekNoticeProperty,
                                  'isUpdating',
                                ],
                                builder:
                                    (
                                      BuildContext context,
                                      WeeklyScheduleViewModel? model,
                                      Set<String>? properties,
                                    ) {
                                      if (model == null ||
                                          !model.visibleWeekLoadFailed) {
                                        return const SizedBox.shrink();
                                      }
                                      return _WeekLoadFailedNotice(
                                        isRetrying: model.isUpdating,
                                        onRetry: model.retryVisibleWeek,
                                      );
                                    },
                              ),
                              PropertyChangeConsumer<
                                WeeklyScheduleViewModel,
                                String
                              >(
                                properties: const [
                                  'isUpdating',
                                  'weekSchedule',
                                ],
                                builder:
                                    (
                                      BuildContext context,
                                      WeeklyScheduleViewModel? model,
                                      Set<String>? properties,
                                    ) {
                                      if (model == null) {
                                        return const SizedBox.shrink();
                                      }
                                      return _TopLoadingIndicator(
                                        isUpdating: model.isUpdating,
                                        showWithoutDelay:
                                            model.visibleWeekNeedsInitialFetch,
                                      );
                                    },
                              ),
                              Positioned(
                                right: 20,
                                bottom: 16,
                                child:
                                    PropertyChangeConsumer<
                                      WeeklyScheduleViewModel,
                                      String
                                    >(
                                      properties: const [
                                        'weekSchedule',
                                        'visibleWeek',
                                        'now',
                                      ],
                                      builder:
                                          (
                                            BuildContext context,
                                            WeeklyScheduleViewModel? model,
                                            Set<String>? properties,
                                          ) {
                                            if (model == null) {
                                              return const SizedBox.shrink();
                                            }
                                            return _buildCurrentWeekButton(
                                              context,
                                              model,
                                            );
                                          },
                                    ),
                              ),
                            ],
                          ),
                        ),
                        PropertyChangeConsumer<WeeklyScheduleViewModel, String>(
                          properties: const ['pendingRenames'],
                          builder:
                              (
                                BuildContext context,
                                WeeklyScheduleViewModel? model,
                                Set<String>? properties,
                              ) {
                                final hasPending =
                                    model != null &&
                                    model.pendingRenames.isNotEmpty;
                                if (hasPending && !_hadPendingRenames) {
                                  WidgetsBinding.instance.addPostFrameCallback((
                                    _,
                                  ) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .hideCurrentSnackBar();
                                    }
                                  });
                                }
                                _hadPendingRenames = hasPending;
                                if (!hasPending) {
                                  return const SizedBox.shrink();
                                }
                                return TimetableRenameReviewSheet(
                                  renames: model.pendingRenames,
                                  availableHeight: constraints.maxHeight,
                                  now: model.now,
                                  onAccept: (rename) => _runRenameAction(
                                    'accept pending rename',
                                    () => viewModel.scheduleProvider
                                        .acceptPendingRename(rename),
                                    sync: true,
                                  ),
                                  onDismiss: (rename) => _runRenameAction(
                                    'dismiss pending rename',
                                    () => viewModel.scheduleProvider
                                        .dismissPendingRename(rename),
                                  ),
                                );
                              },
                        ),
                      ],
                    ),
                    buildErrorDisplay(context),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildAnimatedScheduleViewport(
    BuildContext context,
    WeeklyScheduleViewModel model,
  ) {
    final modelViewport = _resolveTargetViewport(model);
    _lockedViewport ??= modelViewport;
    if (!_isPagerScrolling) {
      _lockedViewport = modelViewport;
    }
    final targetViewport = _isPagerScrolling ? _lockedViewport! : modelViewport;
    final displayedDays = _resolveDisplayedDays(model);

    // The week grid packs up to seven days into a phone's width. Very large
    // font sizes would break class names mid-word, so the grid caps scaling;
    // tapping a class opens its details at the student's full text size.
    final grid = LayoutBuilder(
      builder: (context, constraints) {
        final labelWidth = _hourLabelWidth(context);
        final wideAxisWidth = max(
          ScheduleGridLayout.wide.timeLabelsWidth,
          labelWidth + 8,
        );
        final gridLayout = ScheduleGridLayout.forWidth(
          width: max(0, constraints.maxWidth - wideAxisWidth),
          days: displayedDays,
        );
        return _AnimatedWeeklyViewport(
          targetViewport: targetViewport,
          axisWidth: max(
            gridLayout.timeLabelsWidth,
            labelWidth + (gridLayout.compactPhone ? 4 : 8),
          ),
          gridLayout: gridLayout,
          pagerBuilder: (context, viewportListenable) {
            return _buildWeeklyPager(
              context,
              model,
              viewportListenable,
              targetViewport,
              gridLayout,
            );
          },
        );
      },
    );
    if (MediaQuery.textScalerOf(context).scale(1) <= _maxGridTextScale) {
      return grid;
    }
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _maxGridTextScale,
      child: grid,
    );
  }

  Widget _buildWeeklyPager(
    BuildContext context,
    WeeklyScheduleViewModel model,
    ValueListenable<ScheduleViewport> viewportListenable,
    ScheduleViewport targetViewport,
    ScheduleGridLayout gridLayout,
  ) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollStartNotification) {
          _setPagerScrolling(true);
          viewModel.beginVisiblePaging();
        }
        if (notification is ScrollEndNotification) {
          _setPagerScrolling(false);
          unawaited(_commitVisibleWeekFromPager());
        }
        return false;
      },
      child: PageView.builder(
        key: const ValueKey<String>('weekly_schedule_page_view'),
        controller: _weekPageController,
        physics: const PageScrollPhysics(parent: ClampingScrollPhysics()),
        allowImplicitScrolling: false,
        dragStartBehavior: DragStartBehavior.start,
        onPageChanged: (pageIndex) {
          _currentPageIndex = pageIndex;
        },
        itemBuilder: (context, pageIndex) {
          final weekStart = _weekStartForPage(pageIndex);
          final pageData = _buildPageData(weekStart, model);
          final animatesViewport = pageIndex == _currentPageIndex;
          final pageViewport = animatesViewport
              ? viewportListenable.value
              : targetViewport;

          return RepaintBoundary(
            key: ValueKey<String>('week_page_${weekStart.toIso8601String()}'),
            child: ScheduleWidget(
              schedule: pageData.schedule,
              displayStart: pageData.displayStart,
              displayEnd: pageData.displayEnd,
              onScheduleEntryTap: (entry) {
                _onScheduleEntryTap(context, entry);
              },
              now: model.now,
              displayStartHour: pageViewport.startHour,
              displayEndHour: pageViewport.endHour,
              showTimeLabels: false,
              gridLayout: gridLayout,
              preparedData: pageData.renderData,
              viewportListenable: animatesViewport ? viewportListenable : null,
              targetViewport: targetViewport,
              reminderController: _reminderController,
            ),
          );
        },
      ),
    );
  }

  Future<void> _commitVisibleWeekFromPager() async {
    final page = _weekPageController.hasClients
        ? (_weekPageController.page ?? _currentPageIndex.toDouble()).round()
        : _currentPageIndex;
    _currentPageIndex = page;

    final targetWeekStart = _weekStartForPage(page);
    final targetWeekEnd = toNextWeek(targetWeekStart);
    if (_isApplyingWidgetPayload) {
      viewModel.endVisiblePaging(
        viewModel.currentDateStart,
        viewModel.currentDateEnd,
      );
      return;
    }
    viewModel.endVisiblePaging(targetWeekStart, targetWeekEnd);
    if (isAtSameDay(
      targetWeekStart,
      _normalizeWeekStart(viewModel.currentDateStart),
    )) {
      return;
    }

    await _openVisibleWeek(targetWeekStart);
  }

  bool _pagerSyncScheduled = false;

  /// Safety net: the pager and the model's committed week must never disagree
  /// once navigation settles. If something other than the pager moved the
  /// model (source change, deferred startup), bring the grid to that week.
  void _schedulePagerSyncWithModel(WeeklyScheduleViewModel model) {
    if (_pagerSyncScheduled || !_pagerInitialized) return;
    if (_pageIndexForWeek(model.currentDateStart) == _currentPageIndex) return;
    _pagerSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pagerSyncScheduled = false;
      if (!mounted || _isPagerScrolling || _isApplyingWidgetPayload) return;
      if (!_weekPageController.hasClients) return;
      final targetPage = _pageIndexForWeek(viewModel.currentDateStart);
      final settledPage = (_weekPageController.page ?? _currentPageIndex)
          .round();
      if (targetPage == settledPage && targetPage == _currentPageIndex) return;
      _currentPageIndex = targetPage;
      _weekPageController.jumpToPage(targetPage);
    });
  }

  void _setPagerScrolling(bool value) {
    if (_isPagerScrolling == value) {
      return;
    }
    _isPagerScrolling = value;
  }

  Future<void> _openVisibleWeek(DateTime weekStart) {
    final requestId = ++_weekOpenRequestId;
    return viewModel.openWeekContaining(
      weekStart,
      isCurrentRequest: () => requestId == _weekOpenRequestId,
    );
  }

  _WeekPageData _buildPageData(
    DateTime weekStart,
    WeeklyScheduleViewModel model,
  ) {
    final weekEnd = toNextWeek(weekStart);
    final cachedSchedule = model.getCachedWeek(weekStart, weekEnd);
    final cacheKey = weekStart.toIso8601String();
    final cachedPage = _weekPageDataCache[cacheKey];
    if (cachedPage != null && cachedPage.matches(cachedSchedule)) {
      return cachedPage.pageData;
    }

    final schedule = cachedSchedule ?? Schedule();
    final displayRange = WeeklyScheduleViewModel.resolveWeeklyDisplayRange(
      weekStart,
      cachedSchedule,
    );
    final pageData = _WeekPageData(
      schedule: schedule,
      displayStart: displayRange.start,
      displayEnd: displayRange.end,
      renderData: ScheduleRenderData.prepare(
        schedule: schedule,
        displayStart: displayRange.start,
        displayEnd: displayRange.end,
      ),
    );
    _weekPageDataCache[cacheKey] = _CachedWeekPageData(
      sourceSchedule: cachedSchedule,
      pageData: pageData,
    );
    if (_weekPageDataCache.length > 7) {
      final oldestKey = _weekPageDataCache.keys.firstWhere(
        (key) => key != cacheKey,
        orElse: () => cacheKey,
      );
      if (oldestKey != cacheKey) {
        _weekPageDataCache.remove(oldestKey);
      }
    }
    return pageData;
  }

  void _ensurePagerInitialized() {
    if (_pagerInitialized) return;

    _pagerInitialized = true;
    _anchorWeekStart = _normalizeWeekStart(viewModel.currentDateStart);
  }

  DateTime _normalizeWeekStart(DateTime date) {
    return toStartOfDay(toDayOfWeek(date, DateTime.monday));
  }

  ScheduleViewport _resolveTargetViewport(WeeklyScheduleViewModel model) {
    final startHour = (model.displayStartHour > 0 ? model.displayStartHour : 7)
        .toDouble();
    final endHourRaw = (model.displayEndHour > 0 ? model.displayEndHour : 17)
        .toDouble();
    final endHour = endHourRaw <= startHour + 1 ? startHour + 1 : endHourRaw;
    return ScheduleViewport(startHour: startHour, endHour: endHour);
  }

  int _resolveDisplayedDays(WeeklyScheduleViewModel model) {
    final displayStart = toStartOfDay(
      model.clippedDateStart ?? model.currentDateStart,
    );
    final displayEnd = toStartOfDay(
      model.clippedDateEnd ?? model.currentDateEnd,
    );
    var days = displayEnd.difference(displayStart).inDays + 1;
    if (days > 7) {
      days = 7;
    } else if (days < 5) {
      days = 5;
    }
    return days;
  }

  static const double _maxGridTextScale = 1.3;
  static double? _cachedHourLabelWidth;
  static Object? _cachedHourLabelKey;

  /// Width of the widest hour label at the current text scale, so "10:00"
  /// never wraps onto a second line.
  static double _hourLabelWidth(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    final scaler = MediaQuery.textScalerOf(context);
    final key = (style, scaler);
    if (_cachedHourLabelKey == key && _cachedHourLabelWidth != null) {
      return _cachedHourLabelWidth!;
    }
    final painter = TextPainter(
      text: TextSpan(text: '23:00', style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final width = painter.width.ceilToDouble();
    painter.dispose();
    _cachedHourLabelKey = key;
    _cachedHourLabelWidth = width;
    return width;
  }

  int _pageIndexForWeek(DateTime weekStart) {
    final normalized = _normalizeWeekStart(weekStart);
    final anchor = _anchorWeekStart;
    final normalizedUtc = DateTime.utc(
      normalized.year,
      normalized.month,
      normalized.day,
    );
    final anchorUtc = DateTime.utc(anchor.year, anchor.month, anchor.day);
    final dayDelta = normalizedUtc.difference(anchorUtc).inDays;
    return _initialPageIndex + (dayDelta ~/ _daysPerWeek);
  }

  DateTime _weekStartForPage(int pageIndex) {
    final weekOffset = pageIndex - _initialPageIndex;
    return addDays(_anchorWeekStart, weekOffset * _daysPerWeek);
  }

  void _handleWidgetPayload() {
    if (WidgetNavigationPayloadStore.instance.peekSchedulePayload() == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _applyWidgetPayload();
    });
  }

  Future<void> _applyWidgetPayload() async {
    if (_isApplyingWidgetPayload) return;
    final payload = WidgetNavigationPayloadStore.instance.takeSchedulePayload();
    if (payload == null) return;
    _ensurePagerInitialized();
    _isApplyingWidgetPayload = true;

    try {
      final targetDate = payload.start ?? payload.dayStart ?? DateTime.now();
      final targetWeekStart = _normalizeWeekStart(targetDate);

      developer.log(
        'Widget schedule target date: $targetDate',
        name: 'weekly_schedule_page',
      );
      await viewModel.openWeekContainingFromWidget(targetDate);
      if (!mounted) return;

      final targetPage = _pageIndexForWeek(targetWeekStart);
      _currentPageIndex = targetPage;
      if (_weekPageController.hasClients) {
        _weekPageController.jumpToPage(targetPage);
      }
      await viewModel.prefetchAdjacentWeeks(targetWeekStart);
      if (!mounted) return;
      if (payload.hasEntry) {
        final entry = viewModel.resolveEntryFromPayload(payload);
        if (entry != null) {
          developer.log(
            'Widget schedule entry resolved: ${entry.title}',
            name: 'weekly_schedule_page',
          );
          _onScheduleEntryTap(context, entry);
        } else {
          developer.log(
            'Widget schedule entry not resolved',
            name: 'weekly_schedule_page',
          );
        }
      }
    } finally {
      _isApplyingWidgetPayload = false;
    }
  }

  Widget _buildNavigationHeader(
    BuildContext context,
    WeeklyScheduleViewModel model,
  ) {
    final locale = L.of(context).locale.toString();
    final formatters = _headerFormattersByLocale.putIfAbsent(
      locale,
      () => _WeeklyHeaderDateFormatters(locale),
    );
    final weekStart = model.currentDateStart;
    final weekEnd = model.currentDateEnd.subtract(const Duration(days: 1));
    final weekRange =
        '${formatters.day.format(weekStart)} - ${formatters.day.format(weekEnd)}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatters.month.format(weekStart),
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    weekRange,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).textTheme.bodySmall?.color
                          ?.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_left),
              tooltip: L.of(context).schedulePreviousWeek,
              visualDensity: VisualDensity.compact,
              onPressed: _previousWeek,
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              tooltip: L.of(context).scheduleNextWeek,
              visualDensity: VisualDensity.compact,
              onPressed: _nextWeek,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentWeekButton(
    BuildContext context,
    WeeklyScheduleViewModel model,
  ) {
    final label = L.of(context).scheduleBackToCurrentWeek;
    final currentWeekStart = _normalizeWeekStart(model.currentDateStart);
    final todayWeekStart = _normalizeWeekStart(model.now);
    final icon = currentWeekStart.isBefore(todayWeekStart)
        ? Icons.arrow_forward_rounded
        : Icons.arrow_back_rounded;

    return AnimatedSwitcher(
      duration: _currentWeekButtonFadeDuration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final slideAnimation = Tween<Offset>(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(animation);

        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: slideAnimation, child: child),
        );
      },
      child: !_shouldShowCurrentWeekButton(model)
          ? const SizedBox.shrink()
          : Tooltip(
              message: label,
              child: FloatingActionButton.small(
                key: const ValueKey<String>('weekly_current_week_button'),
                heroTag: null,
                tooltip: label,
                onPressed: _goToToday,
                child: Icon(icon),
              ),
            ),
    );
  }

  Widget buildErrorDisplay(BuildContext context) {
    return PropertyChangeConsumer<WeeklyScheduleViewModel, String>(
      properties: const [
        'updateFailed',
        'initializeFailed',
        WeeklyScheduleViewModel.visibleWeekNoticeProperty,
      ],
      builder:
          (
            BuildContext context,
            WeeklyScheduleViewModel? model,
            Set<String>? properties,
          ) => ErrorDisplay(
            show:
                !(model?.visibleWeekLoadFailed ?? false) &&
                ((model?.updateFailed ?? false) ||
                    (model?.initializeFailed ?? false)),
          ),
    );
  }
}

class _WeekIncompleteBanner extends StatelessWidget {
  final bool isRetrying;
  final Future<void> Function() onRetry;

  const _WeekIncompleteBanner({
    required this.isRetrying,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = L.of(context);
    return Padding(
      key: const ValueKey<String>('weekly_week_incomplete'),
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Material(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Row(
            children: [
              Icon(
                Icons.sync_problem_outlined,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l.scheduleWeekIncomplete,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              TextButton(
                onPressed: isRetrying ? null : () => unawaited(onRetry()),
                child: Text(l.scheduleRetry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeekLoadFailedNotice extends StatelessWidget {
  final bool isRetrying;
  final Future<void> Function() onRetry;

  const _WeekLoadFailedNotice({
    required this.isRetrying,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = L.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Card(
          elevation: 0,
          color: theme.colorScheme.surfaceContainerHigh,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.cloud_off_outlined,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 12),
                Text(
                  l.scheduleWeekLoadFailed,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: isRetrying ? null : () => unawaited(onRetry()),
                  icon: const Icon(Icons.refresh),
                  label: Text(l.scheduleRetry),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekPageData {
  final Schedule schedule;
  final DateTime displayStart;
  final DateTime displayEnd;
  final ScheduleRenderData renderData;

  _WeekPageData({
    required this.schedule,
    required this.displayStart,
    required this.displayEnd,
    required this.renderData,
  });
}

class _CachedWeekPageData {
  final Schedule? sourceSchedule;
  final List<ScheduleEntry> sourceEntries;
  final _WeekPageData pageData;

  _CachedWeekPageData({required this.sourceSchedule, required this.pageData})
    : sourceEntries = List<ScheduleEntry>.unmodifiable(
        sourceSchedule?.entries ?? const <ScheduleEntry>[],
      );

  bool matches(Schedule? schedule) {
    if (!identical(sourceSchedule, schedule)) return false;

    final currentEntries = schedule?.entries ?? const <ScheduleEntry>[];
    if (sourceEntries.length != currentEntries.length) return false;

    // ScheduleEntry's render-affecting fields are immutable, so identity and
    // order are sufficient to detect every in-place list mutation that can
    // change the prepared layout without hashing entry content on each build.
    for (var index = 0; index < currentEntries.length; index++) {
      if (!identical(sourceEntries[index], currentEntries[index])) return false;
    }
    return true;
  }
}

class _TopLoadingIndicator extends StatefulWidget {
  static const Duration _showDelay = Duration(milliseconds: 220);
  static const Duration _minimumVisibleDuration = Duration(milliseconds: 180);

  final bool isUpdating;
  final bool showWithoutDelay;

  const _TopLoadingIndicator({
    required this.isUpdating,
    required this.showWithoutDelay,
  });

  @override
  State<_TopLoadingIndicator> createState() => _TopLoadingIndicatorState();
}

class _TopLoadingIndicatorState extends State<_TopLoadingIndicator> {
  Timer? _showTimer;
  bool _showIndicator = false;
  DateTime? _shownAt;

  @override
  void initState() {
    super.initState();
    _syncFromState();
  }

  @override
  void didUpdateWidget(covariant _TopLoadingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isUpdating == widget.isUpdating &&
        oldWidget.showWithoutDelay == widget.showWithoutDelay) {
      return;
    }
    _syncFromState();
  }

  @override
  void dispose() {
    _showTimer?.cancel();
    super.dispose();
  }

  void _syncFromState() {
    if (widget.isUpdating) {
      if (widget.showWithoutDelay) {
        _showTimer?.cancel();
        _showTimer = null;
        if (_showIndicator) {
          return;
        }
        setState(() {
          _showIndicator = true;
          _shownAt = DateTime.now();
        });
        return;
      }

      if (_showIndicator || _showTimer != null) {
        return;
      }
      _showTimer = Timer(_TopLoadingIndicator._showDelay, () {
        if (!mounted || !widget.isUpdating) {
          _showTimer = null;
          return;
        }
        setState(() {
          _showIndicator = true;
          _shownAt = DateTime.now();
          _showTimer = null;
        });
      });
      return;
    }

    _showTimer?.cancel();
    _showTimer = null;
    if (!_showIndicator) {
      return;
    }

    final shownAt = _shownAt;
    if (shownAt != null) {
      final elapsed = DateTime.now().difference(shownAt);
      final remaining = _TopLoadingIndicator._minimumVisibleDuration - elapsed;
      if (remaining > Duration.zero) {
        _showTimer = Timer(remaining, () {
          if (!mounted || widget.isUpdating) {
            _showTimer = null;
            return;
          }
          setState(() {
            _showIndicator = false;
            _shownAt = null;
            _showTimer = null;
          });
        });
        return;
      }
    }

    setState(() {
      _showIndicator = false;
      _shownAt = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: _showIndicator
          ? const SizedBox(
              key: ValueKey<String>('weekly_schedule_loading_line'),
              child: LinearProgressIndicator(),
            )
          : const SizedBox.shrink(),
    );
  }
}

typedef _WeeklyPagerBuilder = Widget Function(
  BuildContext context,
  ValueListenable<ScheduleViewport> viewportListenable,
);

class _AnimatedWeeklyViewport extends StatefulWidget {
  final ScheduleViewport targetViewport;
  final double axisWidth;
  final ScheduleGridLayout gridLayout;
  final _WeeklyPagerBuilder pagerBuilder;

  const _AnimatedWeeklyViewport({
    required this.targetViewport,
    required this.axisWidth,
    required this.gridLayout,
    required this.pagerBuilder,
  });

  @override
  State<_AnimatedWeeklyViewport> createState() =>
      _AnimatedWeeklyViewportState();
}

class _AnimatedWeeklyViewportState extends State<_AnimatedWeeklyViewport>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final ValueNotifier<ScheduleViewport> _viewport;
  late ScheduleViewport _animationStart;
  late ScheduleViewport _animationTarget;

  @override
  void initState() {
    super.initState();
    _animationStart = widget.targetViewport;
    _animationTarget = widget.targetViewport;
    _viewport = ValueNotifier<ScheduleViewport>(widget.targetViewport);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(_updateViewport);
  }

  @override
  void didUpdateWidget(covariant _AnimatedWeeklyViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.targetViewport == _animationTarget) {
      return;
    }
    _animationStart = _viewport.value;
    _animationTarget = widget.targetViewport;
    _controller.forward(from: 0);
  }

  void _updateViewport() {
    final progress = Curves.easeOutCubic.transform(_controller.value);
    final next = ScheduleViewport.lerp(
      _animationStart,
      _animationTarget,
      progress,
    );
    if (_viewport.value != next) {
      _viewport.value = next;
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_updateViewport)
      ..dispose();
    _viewport.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          key: const ValueKey<String>('weekly_fixed_hour_axis'),
          width: widget.axisWidth,
          child: ValueListenableBuilder<ScheduleViewport>(
            valueListenable: _viewport,
            builder: (context, viewport, _) {
              return _FixedHourAxis(
                dayLabelsHeight: widget.gridLayout.dayLabelsHeight,
                startHour: viewport.startHour,
                endHour: viewport.endHour,
                compactPhone: widget.gridLayout.compactPhone,
              );
            },
          ),
        ),
        Expanded(child: widget.pagerBuilder(context, _viewport)),
      ],
    );
  }
}

class _WeeklyHeaderDateFormatters {
  final DateFormat month;
  final DateFormat day;

  _WeeklyHeaderDateFormatters(String locale)
    : month = DateFormat.yMMMM(locale),
      day = DateFormat('d MMM', locale);
}

class _FixedHourAxis extends StatelessWidget {
  final double dayLabelsHeight;
  final double startHour;
  final double endHour;
  final bool compactPhone;

  const _FixedHourAxis({
    required this.dayLabelsHeight,
    required this.startHour,
    required this.endHour,
    required this.compactPhone,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final visibleHours = (endHour - startHour).clamp(1.0, 24.0);
        final usableHeight = (constraints.maxHeight - dayLabelsHeight).clamp(
          1.0,
          double.infinity,
        );
        final hourHeight = usableHeight / visibleHours;
        final firstHour = startHour.floor();
        final lastHour = endHour.ceil();
        final textColor = Theme.of(context).textTheme.bodyMedium?.color
            ?.withValues(alpha: 0.92);

        return Stack(
          fit: StackFit.expand,
          children: [
            for (var hour = firstHour; hour < lastHour; hour++)
              Positioned(
                top: hourHeight * (hour - startHour) + dayLabelsHeight,
                left: 0,
                right: 0,
                child: Padding(
                  padding: compactPhone
                      ? const EdgeInsets.fromLTRB(2, 2, 2, 6)
                      : const EdgeInsets.fromLTRB(4, 4, 4, 8),
                  child: Text(
                    '$hour:00',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: textColor),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
