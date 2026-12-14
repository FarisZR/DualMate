import 'dart:math' as math;
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/schedule/model/pending_timetable_rename.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class TimetableRenameReviewSheet extends StatefulWidget {
  static const double maxWideWidth = 640.0;
  static const double wideBreakpoint = 600.0;
  static const double wideHorizontalMargin = 56.0;

  final List<PendingTimetableRename> renames;
  final Future<void> Function(PendingTimetableRename rename) onAccept;
  final Future<void> Function(PendingTimetableRename rename) onDismiss;
  final double? availableHeight;
  final DateTime? now;

  const TimetableRenameReviewSheet({
    super.key,
    required this.renames,
    required this.onAccept,
    required this.onDismiss,
    this.availableHeight,
    this.now,
  });

  @override
  State<TimetableRenameReviewSheet> createState() =>
      _TimetableRenameReviewSheetState();
}

class _TimetableRenameReviewSheetState
    extends State<TimetableRenameReviewSheet> {
  bool _collapsed = false;
  TimetableRenameKey? _busyKey;

  @override
  void didUpdateWidget(covariant TimetableRenameReviewSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.renames.isEmpty && widget.renames.isNotEmpty) {
      _collapsed = false;
    }
    if (_busyKey != null && !widget.renames.any((r) => r.key == _busyKey)) {
      _busyKey = null;
    }
  }

  Future<void> _handleAction(
    PendingTimetableRename rename,
    Future<void> Function(PendingTimetableRename) action,
  ) async {
    if (_busyKey != null) return;
    setState(() => _busyKey = rename.key);
    try {
      await action(rename);
    } finally {
      if (mounted) setState(() => _busyKey = null);
    }
  }

  String _formatTime(BuildContext context, DateTime start) {
    final dayDelta = start
        .difference(widget.now ?? DateTime.now())
        .inDays
        .abs();
    final pattern = dayDelta > 6 ? 'E, d MMM, HH:mm' : 'E, HH:mm';
    return DateFormat(pattern, L.of(context).locale.toString()).format(start);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.renames.isEmpty) return const SizedBox.shrink();

    final l = L.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final headerText = widget.renames.length == 1
        ? l.timetableRenameReviewTitle
        : l.timetableRenameReviewTitleMultiple.replaceAll(
            '{count}',
            '${widget.renames.length}',
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final pane = _resolveSheetPane(
          viewportWidth,
          MediaQuery.displayFeaturesOf(context),
        );
        final hostHeight =
            widget.availableHeight ?? MediaQuery.sizeOf(context).height;
        final maxBodyHeight = (hostHeight * 0.34).clamp(112.0, 260.0);

        return Padding(
          padding: EdgeInsets.only(left: pane.left, right: pane.right),
          child: SizedBox(
            width: pane.width,
            child: Material(
              key: const ValueKey<String>('timetable_rename_review_sheet'),
              color: isDark
                  ? colors.surfaceContainerHighest
                  : colors.surfaceContainerLow,
              surfaceTintColor: Colors.transparent,
              elevation: 3,
              shadowColor: Colors.black.withValues(alpha: isDark ? 0.55 : 0.18),
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                side: BorderSide(
                  color: theme.dividerColor.withValues(
                    alpha: isDark ? 0.55 : 0.35,
                  ),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeader(theme, l, headerText),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: _collapsed
                          ? const SizedBox.shrink()
                          : ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: maxBodyHeight,
                              ),
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  0,
                                  20,
                                  14,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (
                                      var i = 0;
                                      i < widget.renames.length;
                                      i++
                                    ) ...[
                                      if (i > 0)
                                        Divider(
                                          height: 17,
                                          color: theme.dividerColor.withValues(
                                            alpha: 0.4,
                                          ),
                                        ),
                                      _buildCandidate(
                                        context,
                                        theme,
                                        l,
                                        widget.renames[i],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(ThemeData theme, L l, String title) => Semantics(
    button: true,
    expanded: !_collapsed,
    label: l.timetableRenameReviewToggleHandle,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v > 120 && !_collapsed) setState(() => _collapsed = true);
        if (v < -120 && _collapsed) setState(() => _collapsed = false);
      },
      child: InkWell(
        key: const ValueKey<String>('timetable_rename_drag_handle'),
        onTap: () => setState(() => _collapsed = !_collapsed),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 10, 16, _collapsed ? 12 : 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 32,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.4,
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      _collapsed ? Icons.expand_less : Icons.expand_more,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildCandidate(
    BuildContext context,
    ThemeData theme,
    L l,
    PendingTimetableRename rename,
  ) {
    final busy = _busyKey != null;
    final message = l.timetableRenameReviewMessage
        .replaceAll('{oldTitle}', rename.oldTitle)
        .replaceAll('{newTitle}', rename.newTitle)
        .replaceAll('{time}', _formatTime(context, rename.candidateStart));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          message,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 6,
          children: [
            TextButton(
              key: ValueKey<String>('timetable_rename_ignore_${rename.key}'),
              onPressed: busy
                  ? null
                  : () => _handleAction(rename, widget.onDismiss),
              child: Text(l.timetableRenameReviewIgnore),
            ),
            FilledButton(
              key: ValueKey<String>('timetable_rename_show_${rename.key}'),
              onPressed: busy
                  ? null
                  : () => _handleAction(rename, widget.onAccept),
              child: Text(l.timetableRenameReviewShow),
            ),
          ],
        ),
      ],
    );
  }

  ({double left, double right, double width}) _resolveSheetPane(
    double viewportWidth,
    List<DisplayFeature> displayFeatures,
  ) {
    final paneOffset = math.max(
      0.0,
      MediaQuery.sizeOf(context).width - viewportWidth,
    );
    for (final f in displayFeatures) {
      final isVertical =
          f.bounds.height > f.bounds.width &&
          (f.type == DisplayFeatureType.hinge ||
              f.state == DisplayFeatureState.postureHalfOpened);
      final localLeft = f.bounds.left - paneOffset;
      final localRight = f.bounds.right - paneOffset;
      if (!isVertical || localLeft <= 0 || localRight >= viewportWidth)
        continue;
      final rightWidth = viewportWidth - localRight;
      final useRight = rightWidth >= localLeft;
      final paneWidth = useRight ? rightWidth : localLeft;
      final width = math.min(
        TimetableRenameReviewSheet.maxWideWidth,
        paneWidth,
      );
      final extra = (paneWidth - width) / 2;
      return useRight
          ? (left: localRight + extra, right: extra, width: width)
          : (
              left: extra,
              right: (viewportWidth - localLeft) + extra,
              width: width,
            );
    }
    if (viewportWidth < TimetableRenameReviewSheet.wideBreakpoint) {
      return (left: 0, right: 0, width: viewportWidth);
    }
    final inset = math.max(
      TimetableRenameReviewSheet.wideHorizontalMargin,
      (viewportWidth - TimetableRenameReviewSheet.maxWideWidth) / 2,
    );
    return (
      left: inset,
      right: inset,
      width: math.max(0, viewportWidth - inset * 2),
    );
  }
}
