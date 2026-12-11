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
import 'package:dualmate/common/ui/widgets/period_buttons.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/common/util/widget_navigation_payload.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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
  final DateFormat dateFormat;
  final ValueListenable<DateTime> selectedDate;

  final void Function(DateTime, List<DateTime>, {bool animate}) onSelect;
  const _CanteenHeader({
    required this.dateFormat,
    required this.selectedDate,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return PropertyChangeConsumer<CanteenViewModel, String>(
      properties: const [
        'selectedLocation',
        CanteenViewModel.weekStateProperty,
      ],
      builder: (context, model, _) {
        if (model == null) return const SizedBox();
        final location = model.selectedLocation;
        final subtitle = location.subtitle;
        final locationText = subtitle == null || subtitle.isEmpty
            ? location.name
            : '${location.name} - $subtitle';
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValueListenableBuilder<DateTime>(
                valueListenable: selectedDate,
                builder: (context, date, _) {
                  final days = model.visibleContentDays;
                  final index = days.indexOf(date);
                  final l = L.of(context);
                  final text = Text(
                    dateFormat.format(date),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w600),
                  );
                  return Row(
                    children: [
                      Expanded(
                        child: MenuAnchor(
                          menuChildren: [
                            for (final day in days)
                              MenuItemButton(
                                trailingIcon: day == date
                                    ? const Icon(Icons.check_rounded)
                                    : null,
                                onPressed: () =>
                                    onSelect(day, model.visibleContentDays),
                                child: Text(
                                  MaterialLocalizations.of(context)
                                      .formatFullDate(day),
                                ),
                              ),
                          ],
                          builder: (context, controller, _) => TextButton(
                            key: const ValueKey('canteen_choose_day'),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              alignment: Alignment.centerLeft,
                            ),
                            onPressed: days.length <= 1
                                ? null
                                : () => controller.isOpen
                                      ? controller.close()
                                      : controller.open(),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(child: text),
                                if (days.length > 1)
                                  const Icon(Icons.expand_more_rounded),
                              ],
                            ),
                          ),
                        ),
                      ),
                      PeriodButtons(
                        previousLabel: l.canteenPreviousDay,
                        nextLabel: l.canteenNextDay,
                        onPrevious: index <= 0
                            ? null
                            : () => onSelect(
                                days[index - 1],
                                days,
                                animate: true,
                              ),
                        onNext: index < 0 || index >= days.length - 1
                            ? null
                            : () => onSelect(
                                days[index + 1],
                                days,
                                animate: true,
                              ),
                      ),
                    ],
                  );
                },
              ),
              Tooltip(
                message: L.of(context).settingsSetupCanteenLocation,
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    alignment: Alignment.centerLeft,
                  ),
                  onPressed: () =>
                      SelectCanteenLocationDialog(model.locationService)
                          .show(context),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.location_on_outlined, size: 18),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          locationText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Icon(Icons.expand_more_rounded, size: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CanteenFilterBar extends StatelessWidget {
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
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final filter in CanteenFilter.values) ...[
                  if (filter != CanteenFilter.all) const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(switch (filter) {
                      CanteenFilter.all => l.canteenFilterAll,
                      CanteenFilter.noPork => l.canteenFilterNoPork,
                      CanteenFilter.vegetarian => l.canteenFilterVegetarian,
                      CanteenFilter.vegan => l.canteenFilterVegan,
                    }),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                    shape: const StadiumBorder(),
                    selected: model.filter == filter,
                    onSelected: (_) => model.setFilter(filter),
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
    final dateFormat = _headerDateFormats.putIfAbsent(
      locale,
      () => DateFormat.MMMEd(locale),
    );

    return PropertyChangeProvider<CanteenViewModel, String>(
      value: viewModel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CanteenHeader(
            dateFormat: dateFormat,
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
      child = Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: MealCard(meal: selection.meals[index]),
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
