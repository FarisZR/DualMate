import 'dart:async';

import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/motion.dart';
import 'package:dualmate/common/ui/widgets/error_display.dart';
import 'package:dualmate/date_management/model/date_entry.dart';
import 'package:dualmate/date_management/model/important_event.dart';
import 'package:dualmate/date_management/model/important_event_section.dart';
import 'package:dualmate/date_management/ui/viewmodels/date_management_view_model.dart';
import 'package:dualmate/date_management/ui/widgets/date_detail_bottom_sheet.dart';
import 'package:dualmate/date_management/ui/widgets/date_filter_options.dart';
import 'package:dualmate/date_management/ui/widgets/dates_agenda_layout.dart';
import 'package:dualmate/date_management/ui/widgets/dates_agenda_row.dart';
import 'package:dualmate/schedule/ui/widgets/schedule_empty_state.dart';
import 'package:dualmate/date_management/ui/widgets/dates_render_data.dart';
import 'package:dualmate/date_management/ui/widgets/dh_mine_dates_table.dart';
import 'package:dualmate/date_management/ui/widgets/important_event_section_heading.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/schedule_entry_detail_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:property_change_notifier/property_change_notifier.dart';
import 'package:provider/provider.dart';

class DateManagementPage extends StatefulWidget {
  @override
  State<DateManagementPage> createState() => _DateManagementPageState();
}

class _DateManagementPageState extends State<DateManagementPage> {
  // Keep one row prepared so 120 Hz scrolling does not build every row at the
  // viewport edge without restoring the old 560 px cold-load layout cost.
  static const double _importantEventsCacheExtent = 140;

  final ScrollController _raplaScrollController = ScrollController();
  Timer? _renderDataTimeTimer;
  bool _raplaAutoloadScheduled = false;

  DatesRenderData? _datesRenderData;
  DateManagementViewModel? _renderedModel;
  List<ImportantEventSection>? _renderedSections;
  List<DateEntry>? _renderedDateEntries;
  String? _renderedLocale;
  int? _renderedDateEntriesKeyIndex;
  int _renderDataTimeVersion = 0;
  int? _renderedTimeVersion;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<DateManagementViewModel>().initialize();
    });
  }

  @override
  void dispose() {
    _renderDataTimeTimer?.cancel();
    _raplaScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.read<DateManagementViewModel>();
    return PropertyChangeProvider<DateManagementViewModel, String>(
      value: viewModel,
      child: PropertyChangeConsumer<DateManagementViewModel, String>(
        properties: const [
          "allDates",
          "importantEventSections",
          "useDhMineForDates",
          "showFutureDates",
          "showPassedDates",
          "currentDateDatabase",
          "currentSelectedYear",
          "raplaUrlValid",
          "bothSourcesUnconfigured",
          "isLoading",
          "isLoadingNextRaplaPage",
          "nextRaplaPageFailed",
          "hasMoreRaplaPages",
          "updateFailed",
        ],
        builder: (context, model, _) {
          if (model == null) return const SizedBox.shrink();
          final loading =
              !model.hasLoadedDates ||
              model.isLoading ||
              (!model.useDhMineForDates && model.isLoadingNextRaplaPage);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (model.useDhMineForDates) DateFilterOptions(viewModel: model),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (model.hasLoadedDates ||
                        model.importantEventSections.isNotEmpty ||
                        model.allDates.isNotEmpty)
                      _buildContent(model, context)
                    else
                      const SizedBox.shrink(),
                    ErrorDisplay(show: model.updateFailed),
                    // A tall viewport can reveal several pages before it fills.
                    // Keep the progress line independent of list extent.
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: AnimatedSwitcher(
                          duration: contentTransitionDuration(context),
                          child: loading
                              ? LinearProgressIndicator(
                                  key: const ValueKey<String>(
                                    'dates_loading_indicator',
                                  ),
                                  semanticsLabel: L.of(context).loading,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildContent(DateManagementViewModel model, BuildContext context) {
    final renderData = _getRenderData(model, context);
    if (model.useDhMineForDates) {
      return RefreshIndicator(
        onRefresh: () => model.updateDates(),
        child: DhMineDatesTable(
          key: ValueKey<String>('dhmine_dates_${model.dateEntriesKeyIndex}'),
          entries: renderData.dateEntries,
          dataKeyIndex: model.dateEntriesKeyIndex,
          onEntryTap: (entry) {
            showDateEntryDetailBottomSheet(context, entry.entry);
          },
        ),
      );
    }

    if (model.bothSourcesUnconfigured) {
      return const ScheduleEmptyState(forDates: true);
    }

    return RefreshIndicator(
      onRefresh: () => model.updateDates(),
      child: _buildImportantEventsList(model, context, renderData),
    );
  }

  DatesRenderData _getRenderData(
    DateManagementViewModel model,
    BuildContext context,
  ) {
    final locale = L.of(context).locale.languageCode;
    final isCurrent =
        _datesRenderData != null &&
        identical(_renderedModel, model) &&
        identical(_renderedSections, model.importantEventSections) &&
        identical(_renderedDateEntries, model.allDates) &&
        _renderedLocale == locale &&
        _renderedDateEntriesKeyIndex == model.dateEntriesKeyIndex &&
        _renderedTimeVersion == _renderDataTimeVersion;
    if (isCurrent) return _datesRenderData!;

    final now = DateTime.now();
    final renderData = DatesRenderData.prepare(
      sections: model.importantEventSections,
      entries: model.allDates,
      locale: locale,
      now: now,
    );
    _datesRenderData = renderData;
    _renderedModel = model;
    _renderedSections = model.importantEventSections;
    _renderedDateEntries = model.allDates;
    _renderedLocale = locale;
    _renderedDateEntriesKeyIndex = model.dateEntriesKeyIndex;
    _renderedTimeVersion = _renderDataTimeVersion;
    _scheduleRenderDataTimeUpdate(renderData.nextPastStateChange, now);
    return renderData;
  }

  void _scheduleRenderDataTimeUpdate(DateTime? nextChange, DateTime now) {
    _renderDataTimeTimer?.cancel();
    if (nextChange == null) return;

    final delay = nextChange.difference(now) + const Duration(milliseconds: 1);
    _renderDataTimeTimer = Timer(delay, () {
      if (!mounted) return;
      setState(() {
        _renderDataTimeVersion++;
      });
    });
  }

  Widget _buildImportantEventsList(
    DateManagementViewModel model,
    BuildContext context,
    DatesRenderData renderData,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScaler = MediaQuery.textScalerOf(context);
        final theme = Theme.of(context);
        final layoutSpec = DatesAgendaLayoutSpec.resolve(
          availableWidth: constraints.maxWidth,
          textScaler: textScaler,
        );

        if (renderData.raplaItems.isEmpty) {
          _scheduleRaplaAutoload(model);
          return ListView(
            controller: _raplaScrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(
              horizontal: layoutSpec.listHorizontalInset,
              vertical: layoutSpec.listVerticalPadding,
            ),
            children: [
              if (!model.isLoading &&
                  !model.isLoadingNextRaplaPage &&
                  !model.nextRaplaPageFailed)
                Center(child: Text(L.of(context).dateManagementRaplaEmpty)),
              _buildRaplaFooter(model, context),
            ],
          );
        }

        _scheduleRaplaAutoload(model);
        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (!model.isLoading &&
                !model.nextRaplaPageFailed &&
                notification.metrics.pixels >=
                    notification.metrics.maxScrollExtent - 200) {
              model.loadNextRaplaPage();
            }
            return false;
          },
          child: ListView.builder(
            key: const Key('rapla_dates_list'),
            controller: _raplaScrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(
              horizontal: layoutSpec.listHorizontalInset,
              vertical: layoutSpec.listVerticalPadding,
            ),
            scrollCacheExtent: ScrollCacheExtent.pixels(
              _importantEventsCacheExtent,
            ),
            addAutomaticKeepAlives: false,
            addSemanticIndexes: false,
            findChildIndexCallback: renderData.indexForKey,
            itemBuilder: (context, index) {
              if (index < renderData.raplaItems.length) {
                final item = renderData.raplaItems[index];
                final child = switch (item.kind) {
                  RaplaListItemKind.sectionHeading =>
                    ImportantEventSectionHeading(
                      data: item.heading!,
                      layoutSpec: layoutSpec,
                      isFirst: index == 0,
                      resolvedTheme: theme,
                    ),
                  RaplaListItemKind.eventRow => ImportantEventAgendaRow(
                    data: item.row!,
                    layoutSpec: layoutSpec,
                    isInExamWeek:
                        item.sectionKind == ImportantEventSectionKind.examWeek,
                    onTap: () => _showImportantEventDetailBottomSheet(
                      item.row!.event.event,
                    ),
                    resolvedTheme: theme,
                  ),
                };
                return KeyedSubtree(
                  key: ValueKey<String>(item.stableKey),
                  child: index == 0
                      ? KeyedSubtree(
                          key: const Key('dates_rapla_first_item'),
                          child: child,
                        )
                      : child,
                );
              }
              return Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _buildRaplaFooter(model, context),
              );
            },
            itemCount: renderData.raplaItems.length + 1,
          ),
        );
      },
    );
  }

  void _scheduleRaplaAutoload(DateManagementViewModel model) {
    if (_raplaAutoloadScheduled) {
      return;
    }
    _raplaAutoloadScheduled = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _raplaAutoloadScheduled = false;
      if (!mounted) return;
      if (!_raplaScrollController.hasClients) return;
      if (!model.hasLoadedDates ||
          model.isLoading ||
          model.isLoadingNextRaplaPage ||
          model.nextRaplaPageFailed ||
          !model.hasMoreRaplaPages) {
        return;
      }

      final position = _raplaScrollController.position;
      if (position.maxScrollExtent <= 0 ||
          position.pixels >= position.maxScrollExtent - 200) {
        model.loadNextRaplaPage();
      }
    });
  }

  Widget _buildRaplaFooter(
    DateManagementViewModel model,
    BuildContext context,
  ) {
    if (model.isLoading || model.isLoadingNextRaplaPage)
      return const SizedBox.shrink();

    if (model.nextRaplaPageFailed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: FilledButton(
            onPressed: () => model.loadNextRaplaPage(bypassCooldown: true),
            child: Text(L.of(context).retry),
          ),
        ),
      );
    }

    if (!model.hasMoreRaplaPages) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(child: Text(L.of(context).noMoreEvents)),
      );
    }

    return const SizedBox(height: 12);
  }

  void showDateEntryDetailBottomSheet(BuildContext context, DateEntry entry) {
    showModalBottomSheet(
      useRootNavigator: true,
      context: context,
      builder: (context) => DateDetailBottomSheet(dateEntry: entry),
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
    );
  }

  void _showImportantEventDetailBottomSheet(ImportantEvent event) {
    final sourceProvider = Provider.of<DateManagementViewModel>(
      context,
      listen: false,
    ).timetableSourceProvider;
    unawaited(
      showScheduleEntryDetailSheet(
        context,
        entry: event.toScheduleEntry(),
        sourceProvider: sourceProvider,
      ),
    );
  }
}
