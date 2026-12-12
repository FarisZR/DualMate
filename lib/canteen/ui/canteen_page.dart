import 'dart:async';
import 'dart:math' as math;

import 'package:dualmate/canteen/ui/canteen_page_sync_coordinator.dart';
import 'package:dualmate/canteen/ui/viewmodels/canteen_render_state.dart';
import 'package:dualmate/canteen/ui/viewmodels/canteen_view_model.dart';
import 'package:dualmate/canteen/model/canteen_filter.dart';
import 'package:dualmate/canteen/ui/widgets/select_canteen_location_dialog.dart';
import 'package:dualmate/canteen/ui/widgets/meal_card.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/logging/performance_telemetry.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/common/util/widget_navigation_payload.dart';
import 'package:dualmate/ui/main_page.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:property_change_notifier/property_change_notifier.dart';
import 'package:provider/provider.dart';

const double kMealListCacheExtent = 240;

ValueKey<String> canteenDayViewKey(DateTime date) {
  return ValueKey<String>(
    'canteen_day_${toStartOfDay(date).toIso8601String()}',
  );
}

String canteenPageContentModeKey(List<DateTime> visibleDays) {
  return 'canteen_page_content';
}

int? findCanteenDayIndexByKey(Key key, List<DateTime> visibleDays) {
  if (key is! ValueKey<String>) {
    return null;
  }

  for (var index = 0; index < visibleDays.length; index++) {
    if (canteenDayViewKey(visibleDays[index]) == key) {
      return index;
    }
  }

  return null;
}

class _CanteenHeader extends StatelessWidget {
  final DateFormat monthFormat;
  final ValueListenable<DateTime> selectedDate;

  const _CanteenHeader({
    required this.monthFormat,
    required this.selectedDate,
  });

  @override
  Widget build(BuildContext context) {
    return PropertyChangeConsumer<CanteenViewModel, String>(
      properties: const ['selectedLocation'],
      builder: (context, model, _) {
        if (model == null) return const SizedBox();
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final location = model.selectedLocation;
        final subtitle = location.subtitle;
        final locationText = subtitle != null && subtitle.isNotEmpty
            ? subtitle
            : location.name;
        final bar = MainBarScope.maybeOf(context);
        return AppBar(
          automaticallyImplyLeading: false,
          primary: bar != null,
          titleSpacing: 16,
          notificationPredicate: (n) => n.metrics.axis == Axis.vertical,
          title: Tooltip(
            message: L.of(context).settingsSetupCanteenLocation,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => SelectCanteenLocationDialog(
                model.locationService,
              ).show(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          locationText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Icon(Icons.expand_more_rounded, size: 22),
                    ],
                  ),
                  ValueListenableBuilder<DateTime>(
                    valueListenable: selectedDate,
                    builder: (context, date, _) => Text(
                      monthFormat.format(date),
                      maxLines: 1,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [...?bar?.actions],
        );
      },
    );
  }
}

class _CanteenDayStrip extends StatefulWidget {
  final ValueListenable<DateTime> selectedDate;
  final void Function(DateTime, List<DateTime>, {bool animate}) onSelect;

  const _CanteenDayStrip({
    required this.selectedDate,
    required this.onSelect,
  });

  @override
  State<_CanteenDayStrip> createState() => _CanteenDayStripState();
}

class _CanteenDayStripState extends State<_CanteenDayStrip> {
  static const double _itemWidth = 56;
  static const double _gap = 6;
  static const double _stride = _itemWidth + _gap;
  static final Map<String, DateFormat> _weekdayFormats = <String, DateFormat>{};

  final ScrollController _scrollController = ScrollController();
  DateTime? _lastScrolledDate;

  @override
  void initState() {
    super.initState();
    widget.selectedDate.addListener(_scrollToSelected);
  }

  @override
  void dispose() {
    widget.selectedDate.removeListener(_scrollToSelected);
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToSelected() {
    if (!mounted) return;
    final model = Provider.of<CanteenViewModel>(context, listen: false);
    _centerDay(widget.selectedDate.value, model.visibleContentDays);
  }

  void _centerDay(DateTime date, List<DateTime> days, {bool animate = true}) {
    final index = days.indexWhere((d) => isAtSameDay(d, date));
    if (index < 0 || !_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent <= 0) return;
    final target = (index * _stride + 16 - (pos.viewportDimension - _itemWidth) / 2)
        .clamp(0.0, pos.maxScrollExtent);
    if ((pos.pixels - target).abs() < 4) return;
    if (animate && !MediaQuery.disableAnimationsOf(context)) {
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scrollController.jumpTo(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final locale = L.of(context).locale.toString();
    final weekdayFormat = _weekdayFormats.putIfAbsent(
      locale,
      () => DateFormat.E(locale),
    );
    return PropertyChangeConsumer<CanteenViewModel, String>(
      properties: const [CanteenViewModel.weekStateProperty],
      builder: (context, model, _) {
        if (model == null) return const SizedBox();
        final days = model.visibleContentDays;
        if (days.isEmpty) return const SizedBox.shrink();
        return ValueListenableBuilder<DateTime>(
          valueListenable: widget.selectedDate,
          builder: (context, selected, _) {
            if (_lastScrolledDate == null ||
                !isAtSameDay(_lastScrolledDate!, selected)) {
              final initial = _lastScrolledDate == null;
              _lastScrolledDate = selected;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _centerDay(selected, days, animate: !initial);
              });
            }
            return SizedBox(
              height: 62,
              child: ListView.separated(
                key: const ValueKey<String>('canteen_day_strip'),
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                itemCount: days.length,
                separatorBuilder: (_, _) => const SizedBox(width: _gap),
                itemBuilder: (context, index) {
                  final day = days[index];
                  final isSelected = isAtSameDay(day, selected);
                  final isToday = isAtSameDay(day, model.today);
                  final radius = BorderRadius.circular(isSelected ? 22 : 16);
                  final fg = isSelected
                      ? colors.onPrimaryContainer
                      : colors.onSurface;
                  return Semantics(
                    button: true,
                    selected: isSelected,
                    label: MaterialLocalizations.of(context).formatFullDate(day),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      width: _itemWidth,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? colors.primaryContainer
                            : colors.surfaceContainerLow,
                        borderRadius: radius,
                        border: isToday && !isSelected
                            ? Border.all(
                                color: colors.primary.withValues(alpha: 0.45),
                              )
                            : null,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          key: ValueKey<String>(
                            'canteen_day_chip_${toStartOfDay(day).toIso8601String()}',
                          ),
                          borderRadius: radius,
                          onTap: () {
                            if (!isSelected) {
                              HapticFeedback.selectionClick().catchError(
                                (Object _) {},
                              );
                            }
                            widget.onSelect(day, days, animate: true);
                          },
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                weekdayFormat.format(day),
                                maxLines: 1,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: isSelected
                                      ? fg
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '${day.day}',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: fg,
                                  fontWeight: isSelected || isToday
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}

class _CanteenFilterBar extends StatelessWidget {
  static const _filters = [
    CanteenFilter.noPork,
    CanteenFilter.vegetarian,
    CanteenFilter.vegan,
  ];

  const _CanteenFilterBar();

  @override
  Widget build(BuildContext context) {
    return PropertyChangeConsumer<CanteenViewModel, String>(
      properties: const ['filter'],
      builder: (context, model, _) {
        if (model == null) return const SizedBox();
        final l = L.of(context);
        return Semantics(
          container: true,
          label: l.filterTitle,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                for (var i = 0; i < _filters.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  FilterChip(
                    label: Text(switch (_filters[i]) {
                      CanteenFilter.noPork => l.canteenFilterNoPork,
                      CanteenFilter.vegetarian => l.canteenFilterVegetarian,
                      CanteenFilter.vegan => l.canteenFilterVegan,
                      CanteenFilter.all => l.canteenFilterAll,
                    }),
                    selected: model.filter == _filters[i],
                    onSelected: (selected) {
                      HapticFeedback.selectionClick().catchError((Object _) {});
                      model.setFilter(
                        selected ? _filters[i] : CanteenFilter.all,
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class CanteenPage extends StatefulWidget {
  @override
  _CanteenPageState createState() => _CanteenPageState();
}

class _CanteenPageState extends State<CanteenPage> {
  static const Duration _initialLoadDelay = Duration(milliseconds: 220);
  static final Map<String, DateFormat> _headerDateFormats =
      <String, DateFormat>{};

  late CanteenViewModel viewModel;
  late PageController pageController;
  late ValueNotifier<int> pageNotifier;
  late ValueNotifier<DateTime> _selectedDateNotifier;
  late CanteenPageSyncCoordinator _pageSyncCoordinator;
  late DateTime baseDate;
  DateTime? _selectedDate;
  DateTime? _lastInteractionWeekStart;
  bool _isApplyingWidgetPayload = false;
  bool _pageSyncRetryScheduled = false;
  bool _visibleDaysSyncScheduled = false;
  @override
  void initState() {
    super.initState();
    viewModel = Provider.of<CanteenViewModel>(context, listen: false);
    viewModel.initialize();
    baseDate = _normalizeToWeekday(viewModel.today);
    _lastInteractionWeekStart = viewModel.weekStartFor(baseDate);
    _selectedDate = viewModel.nearestVisibleContentDay(baseDate);
    final firstIndex = _selectedDate == null
        ? 0
        : viewModel.visibleContentDays.indexOf(_selectedDate!);
    pageController = PageController(initialPage: firstIndex);
    pageNotifier = ValueNotifier<int>(firstIndex);
    _selectedDateNotifier = ValueNotifier<DateTime>(_selectedDate ?? baseDate);
    _pageSyncCoordinator = CanteenPageSyncCoordinator(
      pageController: pageController,
      pageNotifier: pageNotifier,
      isMounted: () => mounted,
      onRetryPendingSync: _retryPendingPageSync,
    );
    WidgetNavigationPayloadStore.instance.addListener(_handleWidgetPayload);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      PerformanceTelemetry.instance.markNavEvent(name: "canteen.entry");
      Future.delayed(_initialLoadDelay, () {
        if (!mounted) return;
        viewModel.primeVisibleWeek(baseDate);
        viewModel.prefetchAdjacentWeeks(baseDate);
        _applyWidgetPayload();
      });
    });
  }

  @override
  void dispose() {
    _pageSyncCoordinator.dispose();
    WidgetNavigationPayloadStore.instance.removeListener(_handleWidgetPayload);
    pageController.dispose();
    pageNotifier.dispose();
    _selectedDateNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    viewModel = Provider.of<CanteenViewModel>(context, listen: false);
    final locale = L.of(context).locale.toString();
    final monthFormat = _headerDateFormats.putIfAbsent(
      locale,
      () => DateFormat.yMMMM(locale),
    );

    return PropertyChangeProvider<CanteenViewModel, String>(
      value: viewModel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CanteenHeader(
            monthFormat: monthFormat,
            selectedDate: _selectedDateNotifier,
          ),
          _CanteenDayStrip(
            selectedDate: _selectedDateNotifier,
            onSelect: _goToVisibleDay,
          ),
          const _CanteenFilterBar(),
          Expanded(
            child: PropertyChangeConsumer<CanteenViewModel, String>(
              properties: const [
                CanteenViewModel.weekStateProperty,
                'selectedLocation',
              ],
              builder: (context, model, _) {
                if (model == null) return const SizedBox();
                final visibleDays = model.visibleContentDays;
                _scheduleVisibleDaysSync(model);
                if (WidgetNavigationPayloadStore.instance
                            .peekCanteenPayload() !=
                        null &&
                    !_isApplyingWidgetPayload) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    _applyWidgetPayload(visibleDays: visibleDays);
                  });
                }
                final loading =
                    visibleDays.isEmpty &&
                    model
                        .dayContentStateFor(_selectedDate ?? baseDate)
                        .isLoading;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildPageContent(model, visibleDays),
                    IgnorePointer(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchOutCurve: Curves.easeInCubic,
                        child: loading
                            ? const _CanteenLoadingSkeletonOverlay()
                            : null,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  DateTime _normalizeToWeekday(DateTime date) {
    var normalized = DateTime(date.year, date.month, date.day);
    if (normalized.weekday == DateTime.saturday) {
      return addDays(normalized, 2);
    }
    if (normalized.weekday == DateTime.sunday) {
      return addDays(normalized, 1);
    }
    return normalized;
  }

  Widget _buildPageContent(CanteenViewModel model, List<DateTime> visibleDays) {
    final pageDates = visibleDays.isEmpty
        ? <DateTime>[_selectedDate ?? baseDate]
        : visibleDays;

    return StretchingOverscrollIndicator(
      axisDirection: AxisDirection.right,
      child: PageView.builder(
        key: const ValueKey<String>('canteen_page_view'),
        controller: pageController,
        allowImplicitScrolling: true,
        findChildIndexCallback: (key) {
          return findCanteenDayIndexByKey(key, pageDates);
        },
        itemCount: pageDates.length,
        onPageChanged: (index) {
          final nextDate = pageDates[index];
          pageNotifier.value = index;
          _setSelectedDate(nextDate);
          PerformanceTelemetry.instance.markNavEvent(
            name: "canteen.pageChanged",
          );

          final nextWeekStart = viewModel.weekStartFor(nextDate);
          if (_lastInteractionWeekStart != nextWeekStart) {
            _lastInteractionWeekStart = nextWeekStart;
            viewModel.refreshVisibleWeekIfStale(nextDate);
            viewModel.prefetchAdjacentWeeksDebounced(nextDate);
          }
        },
        itemBuilder: (context, index) {
          final date = pageDates[index];
          return _CanteenDayView(key: canteenDayViewKey(date), date: date);
        },
      ),
    );
  }

  void _handleWidgetPayload() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyWidgetPayload();
    });
  }

  void _applyWidgetPayload({List<DateTime>? visibleDays}) {
    if (_isApplyingWidgetPayload) return;
    final payload = WidgetNavigationPayloadStore.instance.peekCanteenPayload();
    if (payload == null || payload.dayStart == null) return;

    final targetDate = _normalizeToWeekday(payload.dayStart!);
    final targetWeekStart = viewModel.weekStartFor(targetDate);
    viewModel.primeVisibleWeek(targetDate);
    viewModel.prefetchAdjacentWeeksDebounced(targetDate);

    final hasTargetWeekData = viewModel.hasWeekData(targetWeekStart);
    final isTargetWeekLoading = viewModel.isLoadingWeek(targetWeekStart);
    if (!hasTargetWeekData || isTargetWeekLoading) return;

    if (!pageController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _applyWidgetPayload();
      });
      return;
    }

    final targetWeekVisibleDays = _contentDaysForWeek(targetWeekStart);
    final currentVisibleDays = visibleDays ?? viewModel.visibleContentDays;
    final targetDay =
        _nearestDay(targetDate, targetWeekVisibleDays) ??
        viewModel.nearestVisibleContentDay(
          targetDate,
          precomputedDays: currentVisibleDays,
        );
    if (targetDay == null) {
      WidgetNavigationPayloadStore.instance.takeCanteenPayload();
      return;
    }

    _isApplyingWidgetPayload = true;
    _goToVisibleDay(targetDay, currentVisibleDays);
    WidgetNavigationPayloadStore.instance.takeCanteenPayload();
    _isApplyingWidgetPayload = false;
  }

  void _syncPageForVisibleDays(
    CanteenViewModel model,
    List<DateTime> visibleDays, {
    bool allowRangeRetry = true,
  }) {
    if (visibleDays.isEmpty) return;

    final currentPage =
        pageController.hasClients && pageController.positions.length == 1
        ? pageController.page
        : null;
    final currentTarget = resolveCanteenPageSyncTarget(
      baseDate: baseDate,
      visibleDays: visibleDays,
      selectedDate: _selectedDate,
      currentPage: currentPage,
    );
    final syncedDate = model.nearestVisibleContentDay(
      currentTarget,
      precomputedDays: visibleDays,
    );
    if (syncedDate == null) return;

    final targetIndex = visibleDays.indexWhere(
      (day) => isAtSameDay(day, syncedDate),
    );
    if (targetIndex < 0) return;

    _setSelectedDate(syncedDate);
    if (pageNotifier.value == targetIndex) return;
    if (_pageTargetExceedsMountedPageRange(targetIndex)) {
      _pageSyncCoordinator.markPending();
      if (allowRangeRetry) {
        _schedulePageSyncRetry();
      }
      return;
    }
    if (_pageSyncCoordinator.shouldDeferSync()) {
      _pageSyncCoordinator.markPending();
      return;
    }

    _pageSyncCoordinator.clearPending();
    pageController.jumpToPage(targetIndex);
    pageNotifier.value = targetIndex;
  }

  void _retryPendingPageSync() {
    final model = Provider.of<CanteenViewModel>(context, listen: false);
    _syncPageForVisibleDays(model, model.visibleContentDays);
  }

  void _scheduleVisibleDaysSync(CanteenViewModel model) {
    if (_visibleDaysSyncScheduled) return;
    _visibleDaysSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibleDaysSyncScheduled = false;
      if (!mounted) return;
      _syncPageForVisibleDays(model, model.visibleContentDays);
    });
  }

  bool _pageTargetExceedsMountedPageRange(int targetIndex) {
    if (!pageController.hasClients ||
        pageController.positions.length != 1 ||
        !pageController.position.hasViewportDimension) {
      return false;
    }
    final viewportDimension = pageController.position.viewportDimension;
    if (viewportDimension == 0) return false;
    final maxPage = pageController.position.maxScrollExtent / viewportDimension;
    return targetIndex.toDouble() > maxPage + 0.01;
  }

  void _schedulePageSyncRetry() {
    if (_pageSyncRetryScheduled) return;
    _pageSyncRetryScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pageSyncRetryScheduled = false;
      if (!mounted) return;
      final model = Provider.of<CanteenViewModel>(context, listen: false);
      _syncPageForVisibleDays(
        model,
        model.visibleContentDays,
        allowRangeRetry: false,
      );
    });
  }

  void _goToVisibleDay(
    DateTime targetDay,
    List<DateTime> visibleDays, {
    bool animate = false,
  }) {
    final targetIndex = visibleDays.indexWhere(
      (day) => isAtSameDay(day, targetDay),
    );
    if (targetIndex < 0) return;
    _setSelectedDate(targetDay);

    if (!pageController.hasClients) return;
    if (animate && !MediaQuery.disableAnimationsOf(context)) {
      pageController.animateToPage(
        targetIndex,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      pageController.jumpToPage(targetIndex);
    }

    pageNotifier.value = targetIndex;
  }

  void _setSelectedDate(DateTime date) {
    final normalizedDate = toStartOfDay(date);
    _selectedDate = normalizedDate;
    if (_selectedDateNotifier.value != normalizedDate) {
      _selectedDateNotifier.value = normalizedDate;
    }
  }

  List<DateTime> _contentDaysForWeek(DateTime weekStart) {
    return viewModel.contentDaysForWeek(weekStart);
  }

  DateTime? _nearestDay(DateTime targetDate, List<DateTime> days) {
    if (days.isEmpty) return null;
    final normalizedTarget = toStartOfDay(targetDate);
    var nearest = days.first;
    var minDistance = nearest.difference(normalizedTarget).inDays.abs();

    for (final day in days.skip(1)) {
      final distance = day.difference(normalizedTarget).inDays.abs();
      if (distance < minDistance) {
        nearest = day;
        minDistance = distance;
      }
    }

    return nearest;
  }
}

class _CanteenLoadingSkeletonOverlay extends StatelessWidget {
  const _CanteenLoadingSkeletonOverlay();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final baseColor = colors.surfaceContainerLow;
    final shimmerColor = colors.surfaceContainerHighest;
    return IgnorePointer(
      child: ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: KeyedSubtree(
          key: const ValueKey<String>('canteen_state_loading_shell'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              children: List<Widget>.generate(4, (index) {
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: index == 3 ? 0 : 12),
                    child: _InitialMealSkeletonCard(
                      baseColor: baseColor,
                      shimmerColor: shimmerColor,
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _InitialMealSkeletonCard extends StatelessWidget {
  final Color baseColor;
  final Color shimmerColor;

  const _InitialMealSkeletonCard({
    required this.baseColor,
    required this.shimmerColor,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: baseColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxHeight;
          final firstBarHeight = math.min(12.0, height * 0.18);
          final secondBarHeight = math.min(9.0, height * 0.14);
          return Stack(
            children: [
              Positioned(
                left: 16,
                right: 52,
                top: height * 0.25,
                height: firstBarHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: shimmerColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 110,
                top: height * 0.58,
                height: secondBarHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: shimmerColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CanteenDayView extends StatelessWidget {
  final DateTime date;
  const _CanteenDayView({super.key, required this.date});

  @override
  Widget build(BuildContext context) {
    return Selector<CanteenViewModel, CanteenDayContentState>(
      selector: (context, model) => model.dayContentStateFor(date),
      builder: (context, selection, _) {
        return _CanteenDayContent(selection: selection, date: date);
      },
    );
  }
}

class _CanteenDayContent extends StatelessWidget {
  final DateTime date;
  final CanteenDayContentState selection;

  const _CanteenDayContent({required this.date, required this.selection});

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => context.read<CanteenViewModel>().loadWeek(
        toStartOfDay(toMonday(date)),
        forceRefresh: true,
      ),
      child: ListView.builder(
        key: PageStorageKey<String>('canteen_${date.toIso8601String()}'),
        padding: selection.meals.isNotEmpty
            ? EdgeInsets.fromLTRB(
                16,
                8,
                16,
                16 + MediaQuery.paddingOf(context).bottom,
              )
            : EdgeInsets.zero,
        itemCount: _itemCount(selection),
        addAutomaticKeepAlives: false,
        // ignore: deprecated_member_use
        cacheExtent: kMealListCacheExtent,
        physics: const AlwaysScrollableScrollPhysics(),
        itemBuilder: (context, index) => _buildItem(context, selection, index),
      ),
    );
  }

  int _itemCount(CanteenDayContentState selection) {
    if (selection.isLoading) return 0;
    if (selection.meals.isEmpty) return 1;
    return selection.meals.length;
  }

  Widget _buildItem(
    BuildContext context,
    CanteenDayContentState selection,
    int index,
  ) {
    late final Widget child;
    if (selection.meals.isEmpty) {
      child = _buildEmptyState(context, selection);
    } else {
      final isLast = index == selection.meals.length - 1;
      child = Padding(
        padding: EdgeInsets.only(bottom: isLast ? 0 : 2),
        child: MealCard(
          meal: selection.meals[index],
          first: index == 0,
          last: isLast,
        ),
      );
    }

    if (index != 0) return child;
    return KeyedSubtree(
      key: ValueKey<String>('canteen_state_${_stateKey(selection)}'),
      child: child,
    );
  }

  String _stateKey(CanteenDayContentState selection) {
    final dayKey = toStartOfDay(date).millisecondsSinceEpoch;
    if (selection.isFilteredEmpty) {
      return 'filtered_${selection.filter.name}_$dayKey';
    }
    if (selection.meals.isEmpty) {
      return 'empty_${selection.day.error != null ? 'error' : 'plain'}_$dayKey';
    }
    return 'ready_${selection.meals.length}_$dayKey';
  }

  Widget _buildEmptyState(BuildContext context, CanteenDayContentState state) {
    final l = L.of(context);
    final theme = Theme.of(context);
    final filtered = state.isFilteredEmpty;
    final showError = state.day.error != null;
    final lastUpdated = filtered
        ? null
        : _formatLastUpdated(context, state.day.lastUpdated);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 48, 32, 32),
      child: Column(
        children: [
          if (filtered) ...[
            Icon(
              Icons.filter_alt_off_outlined,
              size: 32,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
          ],
          Text(
            filtered
                ? l.canteenNoFilterMatches
                : showError
                ? l.canteenLoadError
                : l.canteenNoMenuToday,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          if (filtered) ...[
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: () =>
                  context.read<CanteenViewModel>().setFilter(CanteenFilter.all),
              child: Text(l.canteenShowAllMeals),
            ),
          ] else ...[
            if (lastUpdated != null) ...[
              const SizedBox(height: 8),
              Text(
                lastUpdated,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (showError) ...[
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.refresh_rounded),
                label: Text(l.timetableRetry),
                onPressed: () => context.read<CanteenViewModel>().loadWeek(
                  toStartOfDay(toMonday(date)),
                  forceRefresh: true,
                ),
              ),
            ],
            const SizedBox(height: 24),
            Icon(
              showError ? Icons.cloud_off_outlined : Icons.no_meals_outlined,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ],
      ),
    );
  }

  String? _formatLastUpdated(BuildContext context, DateTime? lastUpdated) {
    if (lastUpdated == null) return null;
    final formatted = DateFormat.yMMMd(L.of(context).locale.toString())
        .add_Hm()
        .format(lastUpdated);
    final template = L.of(context).lastUpdatedLabel;
    assert(template.contains("%0"));
    if (!template.contains("%0")) {
      return formatted;
    }
    return template.replaceFirst("%0", formatted);
  }
}
