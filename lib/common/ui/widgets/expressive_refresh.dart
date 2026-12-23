import 'dart:async';
import 'dart:math' as math;

import 'package:dualmate/common/ui/expressive_loading_indicator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// How far the student has pulled. A [progress] of 1 is enough to refresh.
typedef RefreshPull = ({double progress, bool dragging});

const RefreshPull noRefreshPull = (progress: 0, dragging: false);

/// The app's pull to refresh for a single scrolling list: the gesture, its
/// haptics and the expressive indicator over the top of the list.
class ExpressiveRefresh extends StatefulWidget {
  /// Completes once the refresh is over, with whether it succeeded.
  final Future<bool> Function() onRefresh;

  /// Shows the indicator for loads the student did not pull for.
  final bool isLoading;
  final bool showWithoutDelay;
  final Widget child;

  const ExpressiveRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.isLoading = false,
    this.showWithoutDelay = false,
  });

  @override
  State<ExpressiveRefresh> createState() => _ExpressiveRefreshState();
}

class _ExpressiveRefreshState extends State<ExpressiveRefresh> {
  final _pull = ValueNotifier<RefreshPull>(noRefreshPull);

  @override
  void dispose() {
    _pull.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        PullToRefresh(
          pull: _pull,
          onRefresh: widget.onRefresh,
          child: widget.child,
        ),
        RefreshLoadingIndicator(
          pull: _pull,
          isLoading: widget.isLoading,
          showWithoutDelay: widget.showWithoutDelay,
        ),
      ],
    );
  }
}

/// The pull gesture and its haptics without any visuals. Pages that place
/// the [RefreshLoadingIndicator] themselves share [pull] with it.
class PullToRefresh extends StatefulWidget {
  final ValueNotifier<RefreshPull> pull;
  final Future<bool> Function() onRefresh;
  final Widget child;

  const PullToRefresh({
    super.key,
    required this.pull,
    required this.onRefresh,
    required this.child,
  });

  @override
  State<PullToRefresh> createState() => _PullToRefreshState();
}

class _PullToRefreshState extends State<PullToRefresh> {
  // RefreshIndicator arms after a quarter of the viewport.
  static const double _armedViewportFraction = 0.25;

  RefreshIndicatorStatus? _status;
  double _distance = 0;
  bool _succeeded = false;

  Future<void> _refresh() async {
    _succeeded = false;
    _succeeded = await widget.onRefresh();
  }

  void _handleStatus(RefreshIndicatorStatus? status) {
    _status = status;
    switch (status) {
      case RefreshIndicatorStatus.drag:
      case RefreshIndicatorStatus.canceled:
        _reset();
      case RefreshIndicatorStatus.done:
        _reset();
        _vibrate(
          _succeeded
              ? HapticFeedback.successNotification
              : HapticFeedback.errorNotification,
        );
      case RefreshIndicatorStatus.snap:
        widget.pull.value = (progress: 1, dragging: false);
        _vibrate(HapticFeedback.mediumImpact);
      case RefreshIndicatorStatus.refresh:
        widget.pull.value = (progress: 1, dragging: false);
      case RefreshIndicatorStatus.armed:
      case null:
        break;
    }
  }

  void _reset() {
    _distance = 0;
    widget.pull.value = noRefreshPull;
  }

  void _vibrate(Future<void> Function() feedback) {
    feedback().catchError((Object _) {});
  }

  bool _handleScroll(ScrollNotification event) {
    final delta = switch (event) {
      OverscrollNotification(:final overscroll) => overscroll,
      ScrollUpdateNotification(:final scrollDelta) => scrollDelta ?? 0,
      _ => 0.0,
    };
    final viewport = event.metrics.viewportDimension;
    if (delta == 0 ||
        event.depth != 0 ||
        event.metrics.axis != Axis.vertical ||
        viewport <= 0 ||
        (_status != RefreshIndicatorStatus.drag &&
            _status != RefreshIndicatorStatus.armed)) {
      return false;
    }
    _distance = math.max(0, _distance - delta);
    widget.pull.value = (
      progress: clampDouble(
        _distance / (viewport * _armedViewportFraction),
        0,
        1.5,
      ),
      dragging: true,
    );
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator.noSpinner(
      onRefresh: _refresh,
      onStatusChange: _handleStatus,
      child: NotificationListener<ScrollNotification>(
        onNotification: _handleScroll,
        child: widget.child,
      ),
    );
  }
}

/// The expressive indicator that follows a pull and stays while [isLoading].
/// Short loads never flash it.
class RefreshLoadingIndicator extends StatefulWidget {
  static const Duration _showDelay = Duration(milliseconds: 220);
  static const Duration _minimumVisibleDuration = Duration(milliseconds: 180);

  final ValueListenable<RefreshPull> pull;
  final bool isLoading;
  final bool showWithoutDelay;

  /// Distance from the top of the page to where the content starts.
  final double topOffset;

  const RefreshLoadingIndicator({
    super.key,
    required this.pull,
    required this.isLoading,
    this.showWithoutDelay = false,
    this.topOffset = 0,
  });

  @override
  State<RefreshLoadingIndicator> createState() =>
      _RefreshLoadingIndicatorState();
}

class _RefreshLoadingIndicatorState extends State<RefreshLoadingIndicator> {
  Timer? _delay;
  Timer? _minimumVisible;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _syncFromState();
  }

  @override
  void didUpdateWidget(covariant RefreshLoadingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isLoading != widget.isLoading ||
        oldWidget.showWithoutDelay != widget.showWithoutDelay) {
      _syncFromState();
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _minimumVisible?.cancel();
    super.dispose();
  }

  void _syncFromState() {
    _delay?.cancel();
    if (!widget.isLoading) {
      _visible = _minimumVisible?.isActive ?? false;
    } else if (!_visible) {
      if (widget.showWithoutDelay) {
        _show();
      } else {
        _delay = Timer(
          RefreshLoadingIndicator._showDelay,
          () => setState(_show),
        );
      }
    }
  }

  void _show() {
    _visible = true;
    _minimumVisible = Timer(
      RefreshLoadingIndicator._minimumVisibleDuration,
      () {
        if (!widget.isLoading) setState(() => _visible = false);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Align(
        alignment: Alignment.topCenter,
        child: ValueListenableBuilder<RefreshPull>(
          valueListenable: widget.pull,
          builder: (context, pull, _) {
            final target = _visible ? 1.0 : pull.progress;
            return TweenAnimationBuilder<double>(
              tween: Tween(end: target),
              duration: pull.dragging || MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) {
                if (value == 0 && target == 0) return const SizedBox.shrink();
                return Transform.translate(
                  offset: Offset(0, widget.topOffset + 24 * value),
                  child: Transform.scale(
                    scale: clampDouble(value, 0, 1),
                    alignment: Alignment.topCenter,
                    child: ExpressiveLoadingIndicator(
                      progress: pull.dragging && !_visible ? value : null,
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
