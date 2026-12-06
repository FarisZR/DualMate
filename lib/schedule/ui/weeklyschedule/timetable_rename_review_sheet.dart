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
      if (mounted) {
        setState(() => _busyKey = null);
      }
    }
  }

  void _toggleCollapsed() {
    setState(() => _collapsed = !_collapsed);
  }

  String _formatCandidateTime(BuildContext context, DateTime start) {
    final locale = L.of(context).locale.toString();
    final reference = widget.now ?? DateTime.now();
    final dayDelta = start.difference(reference).inDays.abs();
    final pattern = dayDelta > 6 ? 'E, d MMM, HH:mm' : 'E, HH:mm';
    return DateFormat(pattern, locale).format(start);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.renames.isEmpty) {
      return const SizedBox.shrink();
    }

    final l = L.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final sheetColor = isDark
        ? Color.alphaBlend(
            colors.onSurface.withValues(alpha: 0.06),
            colors.surface,
          )
        : colors.surfaceContainerLow;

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
          viewportWidth: viewportWidth,
          displayFeatures: MediaQuery.displayFeaturesOf(context),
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
              color: sheetColor,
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
                    _SheetHeader(
                      title: headerText,
                      collapsed: _collapsed,
                      toggleLabel: l.timetableRenameReviewToggleHandle,
                      onTap: _toggleCollapsed,
                      onCollapse: () {
                        if (!_collapsed) setState(() => _collapsed = true);
                      },
                      onExpand: () {
                        if (_collapsed) setState(() => _collapsed = false);
                      },
                    ),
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
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 8,
                                          ),
                                          child: Divider(
                                            height: 1,
                                            color: theme.dividerColor
                                                .withValues(alpha: 0.4),
                                          ),
                                        ),
                                      _RenameCandidateRow(
                                        rename: widget.renames[i],
                                        message: l.timetableRenameReviewMessage
                                            .replaceAll(
                                              '{oldTitle}',
                                              widget.renames[i].oldTitle,
                                            )
                                            .replaceAll(
                                              '{newTitle}',
                                              widget.renames[i].newTitle,
                                            )
                                            .replaceAll(
                                              '{time}',
                                              _formatCandidateTime(
                                                context,
                                                widget
                                                    .renames[i]
                                                    .candidateStart,
                                              ),
                                            ),
                                        showLabel: l.timetableRenameReviewShow,
                                        ignoreLabel:
                                            l.timetableRenameReviewIgnore,
                                        busy: _busyKey != null,
                                        onAccept: () => _handleAction(
                                          widget.renames[i],
                                          widget.onAccept,
                                        ),
                                        onDismiss: () => _handleAction(
                                          widget.renames[i],
                                          widget.onDismiss,
                                        ),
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

  ({double left, double right, double width}) _resolveSheetPane({
    required double viewportWidth,
    required List<DisplayFeature> displayFeatures,
  }) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final paneOffset = math.max(0.0, screenWidth - viewportWidth);
    for (final feature in displayFeatures) {
      final isVerticalSeparator =
          feature.bounds.height > feature.bounds.width &&
          (feature.type == DisplayFeatureType.hinge ||
              feature.state == DisplayFeatureState.postureHalfOpened);
      if (!isVerticalSeparator) continue;
      final localLeft = feature.bounds.left - paneOffset;
      final localRight = feature.bounds.right - paneOffset;
      if (localLeft <= 0 || localRight >= viewportWidth) continue;
      final leftWidth = localLeft;
      final rightWidth = viewportWidth - localRight;
      if (rightWidth >= leftWidth) {
        final width = math.min(
          TimetableRenameReviewSheet.maxWideWidth,
          rightWidth,
        );
        final extra = (rightWidth - width) / 2;
        return (left: localRight + extra, right: extra, width: width);
      }
      final width = math.min(
        TimetableRenameReviewSheet.maxWideWidth,
        leftWidth,
      );
      final extra = (leftWidth - width) / 2;
      return (
        left: extra,
        right: (viewportWidth - localLeft) + extra,
        width: width,
      );
    }

    final isWide = viewportWidth >= TimetableRenameReviewSheet.wideBreakpoint;
    if (!isWide) {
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

class _SheetHeader extends StatelessWidget {
  final String title;
  final bool collapsed;
  final String toggleLabel;
  final VoidCallback onTap;
  final VoidCallback onCollapse;
  final VoidCallback onExpand;

  const _SheetHeader({
    required this.title,
    required this.collapsed,
    required this.toggleLabel,
    required this.onTap,
    required this.onCollapse,
    required this.onExpand,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final handleColor = theme.colorScheme.onSurfaceVariant.withValues(
      alpha: 0.4,
    );
    return Semantics(
      button: true,
      expanded: !collapsed,
      label: toggleLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity > 120) {
            onCollapse();
          } else if (velocity < -120) {
            onExpand();
          }
        },
        child: InkWell(
          key: const ValueKey<String>('timetable_rename_drag_handle'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 10, 16, collapsed ? 12 : 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 32,
                      height: 4,
                      decoration: BoxDecoration(
                        color: handleColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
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
                        collapsed ? Icons.expand_less : Icons.expand_more,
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
  }
}

class _RenameCandidateRow extends StatelessWidget {
  final PendingTimetableRename rename;
  final String message;
  final String showLabel;
  final String ignoreLabel;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onDismiss;

  const _RenameCandidateRow({
    required this.rename,
    required this.message,
    required this.showLabel,
    required this.ignoreLabel,
    required this.busy,
    required this.onAccept,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
              onPressed: busy ? null : onDismiss,
              child: Text(ignoreLabel),
            ),
            FilledButton(
              key: ValueKey<String>('timetable_rename_show_${rename.key}'),
              onPressed: busy ? null : onAccept,
              child: Text(showLabel),
            ),
          ],
        ),
      ],
    );
  }
}
