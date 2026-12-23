import 'package:dualmate/common/ui/colors.dart';
import 'package:flutter/material.dart';

/// Paints controls pinned below an [AppBar] in the app bar's own color, so the
/// two read as one header while the page scrolls underneath.
class ScrolledUnderSurface extends StatefulWidget {
  final Widget child;

  const ScrolledUnderSurface({super.key, required this.child});

  @override
  State<ScrolledUnderSurface> createState() => _ScrolledUnderSurfaceState();
}

class _ScrolledUnderSurfaceState extends State<ScrolledUnderSurface> {
  ScrollNotificationObserverState? _observer;
  bool _scrolledUnder = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final observer = ScrollNotificationObserver.maybeOf(context);
    if (observer == _observer) return;
    _observer?.removeListener(_handleScroll);
    _observer = observer?..addListener(_handleScroll);
  }

  @override
  void dispose() {
    _observer?.removeListener(_handleScroll);
    super.dispose();
  }

  // Mirrors AppBar, so both switch color in the same frame.
  void _handleScroll(ScrollNotification notification) {
    if (notification is! ScrollUpdateNotification ||
        notification.metrics.axis != Axis.vertical) {
      return;
    }
    final scrolledUnder = notification.metrics.extentBefore > 0;
    if (scrolledUnder == _scrolledUnder) return;
    setState(() => _scrolledUnder = scrolledUnder);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: ColorPalettes.headerColor(theme.colorScheme)
          .resolve({if (_scrolledUnder) WidgetState.scrolledUnder}),
      // Chips paint the canvas color below themselves even when unfilled.
      child: Theme(
        data: theme.copyWith(canvasColor: Colors.transparent),
        child: widget.child,
      ),
    );
  }
}

/// Keeps the header in step with sibling pages that scroll on their own.
///
/// The header only hears from lists while they move. When [selected] turns
/// true this reports where the page's list already is; while it is false,
/// layout changes of the hidden list stay hidden from the header.
class HeaderScrollSync extends StatefulWidget {
  final bool selected;
  final Widget child;

  const HeaderScrollSync({
    super.key,
    required this.selected,
    required this.child,
  });

  @override
  State<HeaderScrollSync> createState() => _HeaderScrollSyncState();
}

class _HeaderScrollSyncState extends State<HeaderScrollSync> {
  @override
  void didUpdateWidget(HeaderScrollSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    }
  }

  void _report() {
    if (!mounted || !widget.selected) return;
    ScrollableState? list;
    void visit(Element element) {
      if (list != null) return;
      if (element case StatefulElement(:final ScrollableState state)
          when state.position.axis == Axis.vertical) {
        list = state;
        return;
      }
      element.visitChildElements(visit);
    }

    context.visitChildElements(visit);
    final position = list?.position;
    if (position == null || !position.hasContentDimensions) return;
    ScrollMetricsNotification(
      metrics: position.copyWith(),
      context: context,
    ).dispatch(context);
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (_) => !widget.selected,
        child: widget.child,
      );
}
