import 'dart:async';

import 'package:animations/animations.dart';

import 'package:dualmate/common/appstart/interaction_idle_coordinator.dart';
import 'package:dualmate/common/logging/performance_telemetry.dart';
import 'package:dualmate/common/ui/app_launch_dialogs.dart';
import 'package:dualmate/common/ui/expressive_loading_indicator.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/text_styles.dart';
import 'package:dualmate/ui/navigation/main_section_controller.dart';
import 'package:dualmate/ui/navigation/navigation_entry.dart';
import 'package:dualmate/ui/navigation/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kiwi/kiwi.dart';
import 'package:provider/provider.dart';

/// Top-bar actions forwarded by [MainPage] to sections that own their AppBar.
class MainBarScope extends InheritedWidget {
  final List<Widget> actions;
  const MainBarScope({super.key, required this.actions, required super.child});
  static MainBarScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MainBarScope>();
  @override
  bool updateShouldNotify(MainBarScope oldWidget) => true;
}

/// Adaptive primary navigation. Sections are mounted on first use and retained.
class MainPage extends StatefulWidget {
  final String? initialRoute;
  final bool showAppLaunchDialogs;
  final List<NavigationEntry>? entries;
  final InteractionIdleCoordinator? interactionCoordinator;

  const MainPage({
    Key? key,
    this.initialRoute,
    this.showAppLaunchDialogs = true,
    this.entries,
    this.interactionCoordinator,
  }) : super(key: key);

  @override
  _MainPageState createState() => _MainPageState();
}

class _MainPageState extends State<MainPage>
    with SingleTickerProviderStateMixin {
  int? _outgoingIndex;
  late final AnimationController _transition;

  static const Duration _initialSectionLoadDelay = Duration(milliseconds: 220);

  late final InteractionIdleCoordinator _interactionCoordinator;
  bool _appLaunchDialogsShown = false;
  Timer? _initialSectionLoadTimer;
  final ValueNotifier<int> _currentEntryIndex = ValueNotifier<int>(0);
  final Map<int, Widget> _sectionCache = <int, Widget>{};
  final Set<int> _loadedSections = <int>{};
  final Set<int> _preparedSections = <int>{};
  final Map<int, InteractionIdleTask> _preparationTasks =
      <int, InteractionIdleTask>{};
  final Map<int, InteractionLease> _pointerLeases = <int, InteractionLease>{};
  final Set<String> _activeScrollInteractions = <String>{};
  List<NavigationEntry> get _entries => widget.entries ?? navigationEntries;

  NavigationEntry get currentEntry => _entries[_currentEntryIndex.value];

  @override
  void initState() {
    super.initState();
    _transition =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 250),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _outgoingIndex = null);
          }
        });
    _interactionCoordinator =
        widget.interactionCoordinator ?? InteractionIdleCoordinator.instance;
    final initialIndex = _targetIndexForRoute(widget.initialRoute);
    if (initialIndex != null) {
      _currentEntryIndex.value = initialIndex;
    }
    MainSectionController.instance.routeSignal.addListener(
      _handleExternalRouteRequest,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _initialSectionLoadTimer?.cancel();
      _initialSectionLoadTimer = Timer(_initialSectionLoadDelay, () {
        if (!mounted) return;
        _requestSectionActivation(_currentEntryIndex.value);
      });
      _handleExternalRouteRequest();
    });
  }

  @override
  void dispose() {
    MainSectionController.instance.routeSignal.removeListener(
      _handleExternalRouteRequest,
    );
    _initialSectionLoadTimer?.cancel();
    for (final task in _preparationTasks.values) {
      task.cancel();
    }
    for (final lease in _pointerLeases.values) {
      lease.release();
    }
    _pointerLeases.clear();
    _endScrollInteractions();
    _transition.dispose();
    _currentEntryIndex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _showAppLaunchDialogsIfNeeded();

    return ChangeNotifierProvider.value(
      value: _currentEntryIndex,
      child: Consumer<ValueNotifier<int>>(
        builder: (BuildContext context, value, Widget? child) {
          final index = value.value;
          final useRail = MediaQuery.sizeOf(context).width >= 600;
          final destinations = _entries;
          final showNavigation = destinations.length > 1;
          final settings = IconButton(
            tooltip: L.of(context).settingsPageTitle,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).pushNamed('settings'),
          );
          final showRail = useRail && showNavigation;
          final sectionOwnsAppBar =
              currentEntry.ownsAppBar && _loadedSections.contains(index);
          final trailingActions = [
            if (_loadedSections.contains(index))
              ...currentEntry.appBarActions(context),
            if (!showRail) settings,
          ];
          AppBar buildSectionAppBar({bool primary = true}) => AppBar(
            key: ValueKey<int>(index),
            automaticallyImplyLeading: false,
            primary: primary,
            notificationPredicate: (n) => n.metrics.axis == Axis.vertical,
            title: Text(
              currentEntry.title(context),
              style: sectionTitleStyle(context),
            ),
            actions: trailingActions,
          );
          return PopScope<Object?>(
            canPop: index == 0,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && index != 0) _selectSection(0);
            },
            child: Listener(
              onPointerDown: (event) {
                _pointerLeases[event.pointer] = _interactionCoordinator
                    .beginInteraction('pointer.${event.pointer}');
              },
              onPointerUp: (event) =>
                  _pointerLeases.remove(event.pointer)?.release(),
              onPointerCancel: (event) =>
                  _pointerLeases.remove(event.pointer)?.release(),
              child: NotificationListener<ScrollNotification>(
                onNotification: _handleScrollNotification,
                child: Scaffold(
                  appBar: showRail || sectionOwnsAppBar
                      ? null
                      : buildSectionAppBar(),
                  body: SafeArea(
                    top: false,
                    bottom: false,
                    child: Row(
                      children: [
                        if (showRail)
                          SafeArea(
                            top: true,
                            right: false,
                            bottom: false,
                            child: NavigationRail(
                              scrollable: true,
                              labelType: NavigationRailLabelType.all,
                              trailingAtBottom: true,
                              trailing: Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: settings,
                              ),
                              selectedIndex: index,
                              onDestinationSelected: (i) =>
                                  _selectSection(i, haptic: true),
                              destinations: [
                                for (final entry in destinations)
                                  NavigationRailDestination(
                                    icon: KeyedSubtree(
                                      key: ValueKey(
                                        'destination_${entry.route}',
                                      ),
                                      child: entry.icon(context),
                                    ),
                                    selectedIcon: KeyedSubtree(
                                      key: ValueKey(
                                        'destination_${entry.route}',
                                      ),
                                      child: entry.selectedIcon(context),
                                    ),
                                    label: Text(entry.navigationLabel(context)),
                                  ),
                              ],
                            ),
                          ),
                        Expanded(
                          key: const ValueKey('section_content'),
                          child: ScrollNotificationObserver(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (showRail && !sectionOwnsAppBar)
                                  buildSectionAppBar(),
                                Expanded(
                                  key: const ValueKey('section_stack_slot'),
                                  child: MainBarScope(
                                    actions: trailingActions,
                                    child: RepaintBoundary(
                                      child: _buildSectionStack(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  bottomNavigationBar: useRail || !showNavigation
                      ? null
                      : NavigationBar(
                          height: 72,
                          selectedIndex: index,
                          onDestinationSelected: (i) =>
                              _selectSection(i, haptic: true),
                          destinations: [
                            for (final entry in destinations)
                              NavigationDestination(
                                key: ValueKey('destination_${entry.route}'),
                                icon: entry.icon(context),
                                selectedIcon: entry.selectedIcon(context),
                                label: entry.navigationLabel(context),
                                tooltip: entry.title(context),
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
  }

  Widget _buildSectionStack(BuildContext context) {
    if (!_loadedSections.contains(_currentEntryIndex.value)) {
      return const Center(
        child: ExpressiveLoadingIndicator(
          key: ValueKey<String>('main_page_initial_placeholder'),
        ),
      );
    }

    // Keep each page mounted in its original slot throughout the fade.
    return Stack(
      fit: StackFit.expand,
      children: List.generate(_entries.length, (index) {
        if (!_loadedSections.contains(index)) return const SizedBox.shrink();
        final active = index == _currentEntryIndex.value;
        final outgoing = index == _outgoingIndex;
        return Offstage(
          offstage: !active && !outgoing,
          child: IgnorePointer(
            ignoring: !active,
            child: ExcludeSemantics(
              excluding: !active,
              child: ExcludeFocus(
                excluding: !active,
                child: FadeThroughTransition(
                  animation: active && _outgoingIndex != null
                      ? _transition
                      : kAlwaysCompleteAnimation,
                  secondaryAnimation: outgoing
                      ? _transition
                      : kAlwaysDismissedAnimation,
                  fillColor: Colors.transparent,
                  child: TickerMode(
                    enabled: active,
                    child: _buildSection(context, index),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildSection(BuildContext context, int index) {
    return _sectionCache.putIfAbsent(
      index,
      () => KeyedSubtree(
        key: ValueKey<String>("main_section_${_entries[index].route}"),
        child: _entries[index].ownsAppBar
            ? ScrollNotificationObserver(
                child: Builder(builder: _entries[index].activate),
              )
            : Builder(builder: _entries[index].activate),
      ),
    );
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    final interactionId =
        'scroll.${identityHashCode(notification.context ?? notification.metrics)}';
    if (notification is ScrollStartNotification) {
      if (_activeScrollInteractions.add(interactionId)) {
        _interactionCoordinator.beginInteraction(interactionId);
      }
    } else if (notification is ScrollEndNotification) {
      if (_activeScrollInteractions.remove(interactionId)) {
        _interactionCoordinator.endInteraction(interactionId);
      }
    }
    return false;
  }

  void _endScrollInteractions() {
    for (final interactionId in _activeScrollInteractions) {
      _interactionCoordinator.endInteraction(interactionId);
    }
    _activeScrollInteractions.clear();
  }

  void _selectSection(int index, {bool haptic = false}) {
    if (index == _currentEntryIndex.value && _loadedSections.contains(index))
      return;
    if (haptic) HapticFeedback.selectionClick().catchError((Object _) {});
    PerformanceTelemetry.instance.markNavEvent(
      name: 'navigation.${_entries[index].route}',
    );
    _requestSectionActivation(index);
  }

  void _setCurrentEntryFromRoute(String? route) {
    final targetIndex = _targetIndexForRoute(route);
    if (targetIndex == null) return;
    _requestSectionActivation(targetIndex);
  }

  int? _targetIndexForRoute(String? route) {
    if (route == null) return null;
    final targetIndex = _entries.indexWhere((entry) => entry.route == route);
    return targetIndex < 0 ? null : targetIndex;
  }

  void _requestSectionActivation(int index) {
    if (index < 0 || index >= _entries.length) return;
    _initialSectionLoadTimer?.cancel();
    // Navigation must never wait for network-backed preparation, or for a
    // fling in the previous section to settle. Preparation itself stays idle.
    unawaited(_prepareSection(index).catchError((_) {}));
    if (_loadedSections.add(index)) setState(() {});
    final previous = _currentEntryIndex.value;
    if (previous == index) return;
    _endScrollInteractions();
    if (_loadedSections.contains(previous) &&
        !MediaQuery.disableAnimationsOf(context)) {
      _outgoingIndex = previous;
      _transition.forward(from: 0);
    } else {
      _transition.stop();
      _outgoingIndex = null;
    }
    _currentEntryIndex.value = index;
  }

  Future<void> _prepareSection(int index) {
    if (_preparedSections.contains(index)) return Future<void>.value();
    final existing = _preparationTasks[index];
    if (existing != null) return existing.future;

    final entry = _entries[index];
    final task = _interactionCoordinator.schedule(
      'navigation.prepare.${identityHashCode(this)}.${entry.route}',
      () async {
        await entry.prepare();
        _preparedSections.add(index);
      },
    );
    _preparationTasks[index] = task;
    unawaited(
      task.future.then<void>(
        (_) {
          if (identical(_preparationTasks[index], task)) {
            _preparationTasks.remove(index);
          }
        },
        onError: (Object _, StackTrace __) {
          if (identical(_preparationTasks[index], task)) {
            _preparationTasks.remove(index);
          }
        },
      ),
    );
    return task.future;
  }

  void _handleExternalRouteRequest() {
    final route = MainSectionController.instance.consumePendingRoute();
    if (route == null) return;
    _setCurrentEntryFromRoute(route);
  }

  void _showAppLaunchDialogsIfNeeded() {
    if (!widget.showAppLaunchDialogs || _appLaunchDialogsShown) return;
    _appLaunchDialogsShown = true;
    _interactionCoordinator.schedule('startup.appLaunchDialogs', () async {
      if (!mounted) return;
      await AppLaunchDialog(KiwiContainer().resolve())
          .showAppLaunchDialogs(context);
    }, delay: const Duration(milliseconds: 1200));
  }
}
