import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/colors.dart';
import 'package:dualmate/common/ui/text_styles.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/reminders/class_reminder_controller.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_current_time_indicator.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_entry_widget.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_grid.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_render_data.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class ScheduleWidget extends StatelessWidget {
  static const double _minimumEventExtent = 6;
  static const double _fullColumnThreshold = 0.999;
  static final Map<String, _ScheduleDateFormatters> _formatterCacheByLocale =
      <String, _ScheduleDateFormatters>{};

  final Schedule schedule;
  final DateTime displayStart;
  final DateTime displayEnd;
  final DateTime now;
  final double displayStartHour;
  final double displayEndHour;
  final ScheduleEntryTapCallback onScheduleEntryTap;
  final ScheduleGridLayout? gridLayout;
  final ScheduleRenderData? preparedData;
  final ValueListenable<ScheduleViewport>? viewportListenable;
  final ScheduleViewport? targetViewport;
  final ClassReminderController? reminderController;

  const ScheduleWidget({
    Key? key,
    required this.schedule,
    required this.displayStart,
    required this.displayEnd,
    required this.onScheduleEntryTap,
    required this.now,
    required this.displayStartHour,
    required this.displayEndHour,
    this.gridLayout,
    this.preparedData,
    this.viewportListenable,
    this.targetViewport,
    this.reminderController,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final width = constraints.biggest.width;
        final height = constraints.biggest.height;
        final renderData =
            preparedData ??
            ScheduleRenderData.prepare(
              schedule: schedule,
              displayStart: displayStart,
              displayEnd: displayEnd,
            );
        final layoutProfile =
            gridLayout ??
            ScheduleGridLayout.forWidth(
              width: width,
              days: renderData.displayedDays,
            );
        final viewport = viewportListenable;
        if (viewport == null) {
          return _buildStaticWithSize(
            context,
            width,
            height,
            renderData,
            layoutProfile,
            ScheduleViewport(
              startHour: displayStartHour,
              endHour: displayEndHour,
            ),
          );
        }

        final target =
            targetViewport ??
            ScheduleViewport(
              startHour: displayStartHour,
              endHour: displayEndHour,
            );

        return _buildAnimatedWithSize(
          context,
          width,
          height,
          renderData,
          layoutProfile,
          viewport,
          target,
        );
      },
    );
  }

  Widget _buildAnimatedWithSize(
    BuildContext context,
    double width,
    double height,
    ScheduleRenderData renderData,
    ScheduleGridLayout layoutProfile,
    ValueListenable<ScheduleViewport> viewport,
    ScheduleViewport target,
  ) {
    final days = renderData.displayedDays;
    final dayLabelsHeight = layoutProfile.dayLabelsHeight;

    final staticLayers = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        _buildEntryLayer(
          dayLabelsHeight,
          _AnimatedScheduleEntryLayer(
            now: now,
            renderData: renderData,
            layoutProfile: layoutProfile,
            viewport: viewport,
            targetViewport: target,
            onScheduleEntryTap: onScheduleEntryTap,
            reminderController: reminderController,
          ),
        ),
        _buildLabelLayer(context, width / days, layoutProfile),
      ],
    );

    return ValueListenableBuilder<ScheduleViewport>(
      valueListenable: viewport,
      child: staticLayers,
      builder: (context, currentViewport, child) {
        final metrics = _ViewportMetrics.from(
          width: width,
          height: height - dayLabelsHeight,
          columns: days,
          viewport: currentViewport,
        );
        final currentTimeIndicator = _buildCurrentTimeIndicatorLayer(
          context,
          days,
          dayLabelsHeight,
          metrics.minuteHeight,
          currentViewport,
        );

        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _buildGridLayer(context, currentViewport, dayLabelsHeight, days),
            child!,
            if (currentTimeIndicator != null) currentTimeIndicator,
          ],
        );
      },
    );
  }

  Widget _buildStaticWithSize(
    BuildContext context,
    double width,
    double height,
    ScheduleRenderData renderData,
    ScheduleGridLayout layoutProfile,
    ScheduleViewport viewport,
  ) {
    final days = renderData.displayedDays;
    final dayLabelsHeight = layoutProfile.dayLabelsHeight;
    final metrics = _ViewportMetrics.from(
      width: width,
      height: height - dayLabelsHeight,
      columns: days,
      viewport: viewport,
    );
    final currentTimeIndicator = _buildCurrentTimeIndicatorLayer(
      context,
      days,
      dayLabelsHeight,
      metrics.minuteHeight,
      viewport,
    );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        _buildGridLayer(context, viewport, dayLabelsHeight, days),
        _buildEntryLayer(
          dayLabelsHeight,
          _withReminderListener(
            reminderController,
            () => Stack(
              clipBehavior: Clip.hardEdge,
              children: _buildEntryWidgets(renderData, metrics, layoutProfile),
            ),
          ),
        ),
        _buildLabelLayer(context, metrics.columnWidth, layoutProfile),
        if (currentTimeIndicator != null) currentTimeIndicator,
      ],
    );
  }

  Widget _buildGridLayer(
    BuildContext context,
    ScheduleViewport viewport,
    double dayLabelsHeight,
    int days,
  ) {
    return ScheduleGrid(
      viewport.startHour,
      viewport.endHour,
      dayLabelsHeight,
      days,
      Theme.of(context).colorScheme.surfaceContainerLowest,
      key: const ValueKey<String>('schedule-grid-layer'),
    );
  }

  Widget _buildEntryLayer(double dayLabelsHeight, Widget child) {
    return RepaintBoundary(
      key: const ValueKey<String>('schedule-entry-layer'),
      child: Padding(
        padding: EdgeInsets.only(top: dayLabelsHeight),
        child: child,
      ),
    );
  }

  Widget _buildLabelLayer(
    BuildContext context,
    double columnWidth,
    ScheduleGridLayout layoutProfile,
  ) {
    return RepaintBoundary(
      key: const ValueKey<String>('schedule-label-layer'),
      child: Stack(
        children: _buildDayLabelWidgets(context, columnWidth, layoutProfile),
      ),
    );
  }

  Widget? _buildCurrentTimeIndicatorLayer(
    BuildContext context,
    int days,
    double dayLabelsHeight,
    double minuteHeight,
    ScheduleViewport viewport,
  ) {
    final geometry = _resolveCurrentTimeIndicatorGeometry(
      days,
      minuteHeight,
      viewport.startHour,
      viewport.endHour,
    );
    if (geometry == null) return null;
    return RepaintBoundary(
      key: const ValueKey<String>('schedule-current-time-indicator-layer'),
      child: Padding(
        padding: EdgeInsets.only(top: dayLabelsHeight),
        child: ScheduleCurrentTimeIndicator(
          dayIndex: geometry.dayIndex,
          columns: days,
          yOffset: geometry.yOffset,
          color: colorCurrentTimeIndicator(context),
        ),
      ),
    );
  }

  _CurrentTimeIndicatorGeometry? _resolveCurrentTimeIndicatorGeometry(
    int days,
    double minuteHeight,
    double displayStartHour,
    double displayEndHour,
  ) {
    final visibleStartDay = toStartOfDay(displayStart);
    final visibleEndDay = toStartOfDay(displayEnd);
    final currentDay = toStartOfDay(now);

    if (currentDay.isBefore(visibleStartDay) ||
        currentDay.isAfter(visibleEndDay)) {
      return null;
    }

    final dayIndex = currentDay.difference(visibleStartDay).inDays;
    if (dayIndex < 0 || dayIndex >= days) return null;

    final nowMinutes = (now.hour * 60) + now.minute;
    final startMinutes = displayStartHour * 60;
    final endMinutes = displayEndHour * 60;
    if (nowMinutes < startMinutes || nowMinutes >= endMinutes) {
      return null;
    }

    final yOffset = (nowMinutes - startMinutes) * minuteHeight;
    return _CurrentTimeIndicatorGeometry(dayIndex: dayIndex, yOffset: yOffset);
  }

  List<Widget> _buildDayLabelWidgets(
    BuildContext context,
    double columnWidth,
    ScheduleGridLayout layoutProfile,
  ) {
    final labelWidgets = <Widget>[];
    final locale = L.of(context).locale;
    final formatters = _formatterCacheByLocale.putIfAbsent(
      locale.toLanguageTag(),
      () => _ScheduleDateFormatters(locale),
    );

    final dayLabelHeight = layoutProfile.dayLabelsHeight;
    final loopEnd = toStartOfDay(tomorrow(displayEnd));
    final fitLabels = MediaQuery.textScalerOf(context).scale(1) > 1.0;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final badgeSize = layoutProfile.compactPhone ? 28.0 : 32.0;

    var i = 0;
    for (
      var columnDate = toStartOfDay(displayStart);
      columnDate.isBefore(loopEnd);
      columnDate = tomorrow(columnDate)
    ) {
      final isToday = isAtSameDay(columnDate, now);
      final dayNumber = formatters.dayNumber.format(columnDate);
      labelWidgets.add(
        Positioned(
          top: 0,
          left: columnWidth * i,
          width: columnWidth,
          height: dayLabelHeight,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: layoutProfile.dayLabelHorizontalPadding,
            ),
            child: _fitIf(
              fitLabels,
              Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    formatters.dayShort.format(columnDate),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    style: textStyleScheduleWidgetColumnTitleDay(context)
                        .copyWith(
                          color: isToday
                              ? colors.primary
                              : colors.onSurfaceVariant,
                          fontWeight: isToday
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    width: badgeSize,
                    height: badgeSize,
                    alignment: Alignment.center,
                    decoration: isToday
                        ? BoxDecoration(
                            color: colors.primary,
                            shape: BoxShape.circle,
                          )
                        : null,
                    child: Text(
                      dayNumber,
                      maxLines: 1,
                      style:
                          (layoutProfile.compactPhone
                                  ? theme.textTheme.titleSmall
                                  : theme.textTheme.titleMedium)
                              ?.copyWith(
                                color: isToday
                                    ? colors.onPrimary
                                    : colors.onSurface,
                                fontWeight: isToday
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                height: 1.0,
                              ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      i++;
    }

    return labelWidgets;
  }

  static Widget _fitIf(bool fit, Widget child) => fit
      ? FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: child,
        )
      : child;

  List<Widget> _buildEntryWidgets(
    ScheduleRenderData renderData,
    _ViewportMetrics metrics,
    ScheduleGridLayout layoutProfile,
  ) {
    if (renderData.schedule.entries.isEmpty) return <Widget>[];

    final entryWidgets = <Widget>[];
    final entriesByColumn = renderData.entriesByDay;
    for (var dayIndex = 0; dayIndex < renderData.displayedDays; dayIndex++) {
      for (final prepared in entriesByColumn[dayIndex]) {
        final rect = _resolveEntryRect(
          prepared: prepared,
          dayIndex: dayIndex,
          metrics: metrics,
          layoutProfile: layoutProfile,
        );
        entryWidgets.add(
          Positioned.fromRect(
            rect: rect,
            child: _buildScheduleEntryWidget(
              now: now,
              metrics: metrics,
              prepared: prepared,
              rect: rect,
              onScheduleEntryTap: onScheduleEntryTap,
              reminderController: reminderController,
            ),
          ),
        );
      }
    }

    return entryWidgets;
  }
}

Widget _withReminderListener(
  ClassReminderController? reminders,
  Widget Function() builder,
) {
  if (reminders == null) return builder();
  return AnimatedBuilder(animation: reminders, builder: (_, __) => builder());
}

Widget _buildScheduleEntryWidget({
  required DateTime now,
  required _ViewportMetrics metrics,
  required PreparedScheduleEntry prepared,
  required Rect rect,
  required ScheduleEntryTapCallback onScheduleEntryTap,
  required ClassReminderController? reminderController,
}) {
  final entry = prepared.entry;
  final reminderRule = reminderController?.ruleFor(entry);
  return ScheduleEntryWidget(
    scheduleEntry: entry,
    elapsedFraction: _elapsedFraction(entry, now, rect, metrics),
    onScheduleEntryTap: onScheduleEntryTap,
    renderedWidth: rect.width,
    renderedHeight: rect.height,
    reminderActive: reminderRule != null,
    reminderPaused:
        reminderRule != null && (reminderController?.remindersPaused ?? false),
  );
}

double _elapsedFraction(
  ScheduleEntry entry,
  DateTime now,
  Rect rect,
  _ViewportMetrics metrics,
) {
  if (!entry.end.isAfter(now)) return 1;
  if (!entry.start.isBefore(now)) return 0;

  // Match the minute line, accounting for the gaps between adjacent cards.
  final lineY =
      metrics.hourHeight * (now.hour - metrics.startHour) +
      metrics.minuteHeight * now.minute;
  return ((lineY - rect.top) / rect.height).clamp(0.0, 1.0);
}

Rect _resolveEntryRect({
  required PreparedScheduleEntry prepared,
  required int dayIndex,
  required _ViewportMetrics metrics,
  required ScheduleGridLayout layoutProfile,
}) {
  final entry = prepared.entry;
  final rawYStart =
      metrics.hourHeight * (entry.start.hour - metrics.startHour) +
      metrics.minuteHeight * entry.start.minute;
  final rawYEnd =
      metrics.hourHeight * (entry.end.hour - metrics.startHour) +
      metrics.minuteHeight * entry.end.minute;
  final rawEntryLeft = metrics.columnWidth * prepared.leftColumn;
  final rawEntryWidth =
      metrics.columnWidth * (prepared.rightColumn - prepared.leftColumn);

  final compactMinInset = layoutProfile.compactPhone ? 0.1 : 1.0;
  final verticalInset =
      rawYEnd - rawYStart > (layoutProfile.eventVerticalGap + 6)
      ? layoutProfile.eventVerticalGap / 2
      : compactMinInset;
  final spansMultipleOverlapColumns =
      (prepared.rightColumn - prepared.leftColumn) <
      ScheduleWidget._fullColumnThreshold;
  final overlapMinInset = layoutProfile.compactPhone ? 0.25 : 1.0;
  final horizontalInset = spansMultipleOverlapColumns
      ? (rawEntryWidth > (layoutProfile.overlapColumnGap + 10)
            ? layoutProfile.overlapColumnGap / 2
            : overlapMinInset)
      : layoutProfile.dayBoundaryInset;

  final top = rawYStart + verticalInset;
  final height = (rawYEnd - rawYStart - (verticalInset * 2))
      .clamp(ScheduleWidget._minimumEventExtent, double.infinity)
      .toDouble();
  final left =
      (metrics.columnWidth * dayIndex) + rawEntryLeft + horizontalInset;
  final width = (rawEntryWidth - (horizontalInset * 2))
      .clamp(ScheduleWidget._minimumEventExtent, double.infinity)
      .toDouble();

  return Rect.fromLTWH(left, top, width, height);
}

class _ViewportMetrics {
  final double columnWidth;
  final double hourHeight;
  final double minuteHeight;
  final double startHour;

  const _ViewportMetrics({
    required this.columnWidth,
    required this.hourHeight,
    required this.minuteHeight,
    required this.startHour,
  });

  factory _ViewportMetrics.from({
    required double width,
    required double height,
    required int columns,
    required ScheduleViewport viewport,
  }) {
    final visibleHours = (viewport.endHour - viewport.startHour).clamp(
      1.0,
      24.0,
    );
    final hourHeight = height / visibleHours;
    return _ViewportMetrics(
      columnWidth: width / columns,
      hourHeight: hourHeight,
      minuteHeight: hourHeight / 60,
      startHour: viewport.startHour,
    );
  }
}

class _AnimatedScheduleEntryLayer extends StatelessWidget {
  final DateTime now;
  final ScheduleRenderData renderData;
  final ScheduleGridLayout layoutProfile;
  final ValueListenable<ScheduleViewport> viewport;
  final ScheduleViewport targetViewport;
  final ScheduleEntryTapCallback onScheduleEntryTap;
  final ClassReminderController? reminderController;

  const _AnimatedScheduleEntryLayer({
    required this.now,
    required this.renderData,
    required this.layoutProfile,
    required this.viewport,
    required this.targetViewport,
    required this.onScheduleEntryTap,
    this.reminderController,
  });

  @override
  Widget build(BuildContext context) {
    return _withReminderListener(reminderController, _buildContent);
  }

  Widget _buildContent() {
    final slots = <_PreparedEntrySlot>[];
    for (
      var dayIndex = 0;
      dayIndex < renderData.entriesByDay.length;
      dayIndex++
    ) {
      for (final entry in renderData.entriesByDay[dayIndex]) {
        slots.add(_PreparedEntrySlot(dayIndex: dayIndex, entry: entry));
      }
    }
    if (slots.isEmpty) return const SizedBox.expand();

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final targetMetrics = _ViewportMetrics.from(
          width: size.width,
          height: size.height,
          columns: renderData.displayedDays,
          viewport: targetViewport,
        );
        return ClipRect(
          child: CustomMultiChildLayout(
            delegate: _ScheduleEntryLayoutDelegate(
              slots: slots,
              columns: renderData.displayedDays,
              layoutProfile: layoutProfile,
              viewport: viewport,
            ),
            children: <Widget>[
              for (var index = 0; index < slots.length; index++)
                LayoutId(
                  id: index,
                  child: _buildScheduleEntryWidget(
                    now: now,
                    metrics: targetMetrics,
                    prepared: slots[index].entry,
                    rect: _resolveEntryRect(
                      prepared: slots[index].entry,
                      dayIndex: slots[index].dayIndex,
                      metrics: targetMetrics,
                      layoutProfile: layoutProfile,
                    ),
                    onScheduleEntryTap: onScheduleEntryTap,
                    reminderController: reminderController,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ScheduleEntryLayoutDelegate extends MultiChildLayoutDelegate {
  final List<_PreparedEntrySlot> slots;
  final int columns;
  final ScheduleGridLayout layoutProfile;
  final ValueListenable<ScheduleViewport> viewport;

  _ScheduleEntryLayoutDelegate({
    required this.slots,
    required this.columns,
    required this.layoutProfile,
    required this.viewport,
  }) : super(relayout: viewport);

  @override
  void performLayout(Size size) {
    final metrics = _ViewportMetrics.from(
      width: size.width,
      height: size.height,
      columns: columns,
      viewport: viewport.value,
    );
    for (var index = 0; index < slots.length; index++) {
      final slot = slots[index];
      final rect = _resolveEntryRect(
        prepared: slot.entry,
        dayIndex: slot.dayIndex,
        metrics: metrics,
        layoutProfile: layoutProfile,
      );
      layoutChild(index, BoxConstraints.tight(rect.size));
      positionChild(index, rect.topLeft);
    }
  }

  @override
  bool shouldRelayout(covariant _ScheduleEntryLayoutDelegate oldDelegate) {
    return !identical(slots, oldDelegate.slots) ||
        columns != oldDelegate.columns ||
        layoutProfile != oldDelegate.layoutProfile ||
        !identical(viewport, oldDelegate.viewport);
  }
}

class _PreparedEntrySlot {
  final int dayIndex;
  final PreparedScheduleEntry entry;

  const _PreparedEntrySlot({required this.dayIndex, required this.entry});
}

class ScheduleGridLayout {
  static const wide = ScheduleGridLayout._(
    compactPhone: false,
    dayLabelsHeight: 72,
    timeLabelsWidth: 54,
    overlapColumnGap: 6,
    eventVerticalGap: ScheduleGrid.cellGap,
    dayLabelHorizontalPadding: 4,
    dayBoundaryInset: ScheduleGrid.cellGap / 2,
  );

  static const _compact = ScheduleGridLayout._(
    compactPhone: true,
    dayLabelsHeight: 52,
    timeLabelsWidth: 46,
    overlapColumnGap: 0.8,
    eventVerticalGap: ScheduleGrid.cellGap,
    dayLabelHorizontalPadding: 2,
    dayBoundaryInset: ScheduleGrid.cellGap / 2,
  );

  factory ScheduleGridLayout.forWidth({
    required double width,
    required int days,
  }) {
    assert(days > 0, 'days must be positive');
    return width <= 430 || width / days <= 64 ? _compact : wide;
  }

  final bool compactPhone;
  final double dayLabelsHeight;
  final double timeLabelsWidth;
  final double overlapColumnGap;
  final double eventVerticalGap;
  final double dayLabelHorizontalPadding;
  final double dayBoundaryInset;

  const ScheduleGridLayout._({
    required this.compactPhone,
    required this.dayLabelsHeight,
    required this.timeLabelsWidth,
    required this.overlapColumnGap,
    required this.eventVerticalGap,
    required this.dayLabelHorizontalPadding,
    required this.dayBoundaryInset,
  });
}

class _ScheduleDateFormatters {
  final DateFormat dayShort;
  final DateFormat dayNumber;

  _ScheduleDateFormatters(Locale locale)
    : dayShort = DateFormat("E", locale.toLanguageTag()),
      dayNumber = DateFormat("d", locale.toLanguageTag());
}

class _CurrentTimeIndicatorGeometry {
  final int dayIndex;
  final double yOffset;

  const _CurrentTimeIndicatorGeometry({
    required this.dayIndex,
    required this.yOffset,
  });
}
