import 'dart:async';
import 'dart:developer' as developer;

import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/colors.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/native/widget/widget_helper.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/reminders/class_reminder.dart';
import 'package:dualmate/schedule/reminders/class_reminder_controller.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/reminder_configuration_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:kiwi/kiwi.dart';

Future<bool?> showScheduleEntryDetailSheet(
  BuildContext context, {
  required ScheduleEntry entry,
  required ScheduleSourceProvider sourceProvider,
  ClassReminderController? reminderController,
}) => showModalBottomSheet<bool>(
  useRootNavigator: true,
  context: context,
  isScrollControlled: true,
  clipBehavior: Clip.antiAlias,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28.0)),
  ),
  builder: (_) => ScheduleEntryDetailBottomSheet(
    scheduleEntry: entry,
    reminderController: reminderController,
    onHideClass: () => _setEntryHidden(
      context,
      entry,
      sourceProvider: sourceProvider,
      reminderController: reminderController,
      hidden: true,
    ),
  ),
);

ScaffoldFeatureController<SnackBar, SnackBarClosedReason>
showScheduleUndoSnackBar(
  BuildContext context,
  String message,
  VoidCallback onUndo, {
  double? width,
  Duration duration = const Duration(seconds: 4),
}) {
  final theme = Theme.of(context);
  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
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

void syncScheduleSideEffects({
  ClassReminderController? reminderController,
  bool widgets = true,
  bool reminders = true,
}) {
  final container = KiwiContainer();
  if (widgets && container.isRegistered<WidgetHelper>()) {
    unawaited(
      _sync('widgets', () => container.resolve<WidgetHelper>().requestWidgetRefresh()),
    );
  }
  if (!reminders) return;
  final controller =
      reminderController ??
      (container.isRegistered<ClassReminderController>()
          ? container.resolve<ClassReminderController>()
          : null);
  if (controller == null) return;
  unawaited(
    _sync('reminders', () async {
      await controller.waitForSourceChange();
      await controller.reconcileUpcoming(waitForCompletion: true);
    }),
  );
}

Future<bool> _setEntryHidden(
  BuildContext context,
  ScheduleEntry entry, {
  required ScheduleSourceProvider sourceProvider,
  ClassReminderController? reminderController,
  required bool hidden,
}) async {
  try {
    if (!await sourceProvider.setModuleIncluded(entry, !hidden)) return false;
  } catch (error, trace) {
    developer.log(
      'Failed to update module visibility',
      name: 'schedule_entry_detail_bottom_sheet',
      error: error,
      stackTrace: trace,
    );
    if (!hidden && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(L.of(context).timetableSaveError)));
    }
    return false;
  }

  syncScheduleSideEffects(
    reminderController: reminderController,
    reminders: !hidden || !context.mounted,
  );
  if (hidden && context.mounted) {
    final controller = showScheduleUndoSnackBar(
      context,
      L.of(context).scheduleEntryDetailClassHidden.replaceAll('{className}', entry.title),
      () => unawaited(
        _setEntryHidden(
          context,
          entry,
          sourceProvider: sourceProvider,
          reminderController: reminderController,
          hidden: false,
        ),
      ),
    );
    unawaited(
      controller.closed.then((reason) {
        if (reason != SnackBarClosedReason.action) {
          syncScheduleSideEffects(
            reminderController: reminderController,
            widgets: false,
          );
        }
      }),
    );
  }
  return true;
}

Future<void> _sync(String target, Future<void> Function() action) async {
  try {
    await action();
  } catch (error, trace) {
    developer.log(
      'Failed to sync $target after visibility change',
      name: 'schedule_entry_detail_bottom_sheet',
      error: error,
      stackTrace: trace,
    );
  }
}

/// Expandable detail sheet for a schedule entry.
///
/// The sheet has exactly two settle states: standard and fully expanded. The
/// built-in [DraggableScrollableSheet] snap is disabled because it animates
/// with a constant velocity (linear) and emits no haptic. Instead snapping is
/// driven manually via [DraggableScrollableController.animateTo] using a snappy
/// Material 3 decelerate ([Curves.easeOutCubic]).
///
/// A selection haptic fires every time the sheet *arrives* at either state,
/// whether the user snapped it there or dragged it there themselves, per
/// https://m3.material.io/styles/motion/transitions/transition-patterns
class ScheduleEntryDetailBottomSheet extends StatefulWidget {
  final ScheduleEntry scheduleEntry;
  final ClassReminderController? reminderController;
  final Future<bool> Function()? onHideClass;

  const ScheduleEntryDetailBottomSheet({
    Key? key,
    required this.scheduleEntry,
    this.reminderController,
    this.onHideClass,
  }) : super(key: key);

  @override
  State<ScheduleEntryDetailBottomSheet> createState() =>
      _ScheduleEntryDetailBottomSheetState();
}

class _ScheduleEntryDetailBottomSheetState
    extends State<ScheduleEntryDetailBottomSheet> {
  static const double _minChildSize = 0.25;
  static const double _initialChildSize = 0.45; // standard state
  static const double _maxChildSize = 0.9; // fully expanded state

  // A release below this snaps back to standard; above it snaps to expanded.
  static const double _expandThreshold =
      (_initialChildSize + _maxChildSize) / 2;

  // Snappy Material 3 decelerate so the sheet locks into place quickly rather
  // than slowly easing across (see m3.material.io/styles/motion).
  static const Duration _snapDuration = Duration(milliseconds: 200);
  static const Curve _snapCurve = Curves.easeOutCubic;

  static const double _stateTolerance = 0.01;

  final DraggableScrollableController _controller =
      DraggableScrollableController();
  bool _isSnapping = false;
  bool _hiding = false;
  bool _hideFailed = false;
  ClassReminderController? _reminderController;

  // The state the sheet currently sits within tolerance of, so a haptic fires
  // exactly once each time it *arrives* at a state — by snap or by manual drag.
  // Initialized to the standard state since the sheet opens there.
  double? _reachedState = _initialChildSize;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onSizeChanged);
    _reminderController = widget.reminderController;
    final container = KiwiContainer();
    if (_reminderController == null &&
        container.isRegistered<ClassReminderController>()) {
      _reminderController = container.resolve<ClassReminderController>();
    }
    _reminderController?.addListener(_onReminderStateChanged);
  }

  @override
  void dispose() {
    _reminderController?.removeListener(_onReminderStateChanged);
    _controller.removeListener(_onSizeChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onReminderStateChanged() {
    if (mounted) setState(() {});
  }

  /// Fires a selection haptic whenever the sheet arrives at a settle state and
  /// clears the snap guard on normal completion.
  void _onSizeChanged() {
    if (!mounted || !_controller.isAttached) return;
    final size = _controller.size;
    if ((size - _maxChildSize).abs() <= _stateTolerance) {
      if (_reachedState != _maxChildSize) {
        _reachedState = _maxChildSize;
        _triggerHaptic();
      }
      _isSnapping = false; // snap completed: arrived at expanded
    } else if ((size - _initialChildSize).abs() <= _stateTolerance) {
      if (_reachedState != _initialChildSize) {
        _reachedState = _initialChildSize;
        _triggerHaptic();
      }
      _isSnapping = false; // snap completed: arrived at standard
    } else {
      _reachedState = null;
    }
  }

  double _targetForSize(double size) =>
      size < _expandThreshold ? _initialChildSize : _maxChildSize;

  bool _isAtSnap(double size) =>
      (size - _minChildSize).abs() <= _stateTolerance ||
      (size - _initialChildSize).abs() <= _stateTolerance ||
      (size - _maxChildSize).abs() <= _stateTolerance;

  void _onScrollEnd() {
    if (!mounted || !_controller.isAttached || _isSnapping) return;
    final size = _controller.size;
    if (_isAtSnap(size)) return;
    _snapTo(_targetForSize(size));
  }

  void _snapTo(double target) {
    if (!mounted || !_controller.isAttached || _isSnapping) return;
    _isSnapping = true;
    // Fire-and-forget: animateTo's returned future never completes when the
    // user interrupts the snap, so the guard is cleared in _onSizeChanged or
    // when a new drag starts (ScrollStartNotification in build).
    _controller.animateTo(target, duration: _snapDuration, curve: _snapCurve);
  }

  void _triggerHaptic() {
    HapticFeedback.selectionClick().catchError((Object _) {});
  }

  Future<void> _hideClass() async {
    final onHideClass = widget.onHideClass;
    if (_hiding || onHideClass == null) return;
    setState(() {
      _hiding = true;
      _hideFailed = false;
    });
    var hidden = false;
    try {
      hidden = await onHideClass();
      if (hidden && mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _hiding = false;
          _hideFailed = !hidden;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollStartNotification &&
            notification.depth == 0) {
          _isSnapping = false;
        }
        if (notification is ScrollEndNotification &&
            notification.depth == 0 &&
            !_isSnapping) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _onScrollEnd());
        }
        return false;
      },
      child: DraggableScrollableSheet(
        expand: false,
        controller: _controller,
        initialChildSize: _initialChildSize,
        minChildSize: _minChildSize,
        maxChildSize: _maxChildSize,
        snap: false,
        builder: (context, scrollController) => ColoredBox(
          color: Theme.of(context).colorScheme.surface,
          child: SingleChildScrollView(
            controller: scrollController,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                child: _buildContent(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entry = widget.scheduleEntry;
    final locale = L.of(context).locale.languageCode;
    final timeFormat = DateFormat.Hm(locale);
    final dateFormat = DateFormat.MMMEd(locale);
    final timeRange =
        '${timeFormat.format(entry.start)} – ${timeFormat.format(entry.end)}';
    final dateLabel = isAtSameDay(entry.start, entry.end)
        ? dateFormat.format(entry.start)
        : '${dateFormat.format(entry.start)} – ${dateFormat.format(entry.end)}';
    final actions = <Widget>[
      if (widget.onHideClass != null) _buildHideClassButton(context),
      if (_reminderController != null) _buildReminderButton(context),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 32,
            height: 4,
            decoration: BoxDecoration(
              color: colors.onSurfaceVariant.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        const SizedBox(height: 16),
        ScheduleEntryDetailHeaderLayout(
          leading: const SizedBox.shrink(),
          trailingExtent: actions.isEmpty ? 0 : actions.length * 48.0 + 8.0,
          title: Text(
            entry.title,
            softWrap: true,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
          trailing: actions.isEmpty
              ? null
              : Row(mainAxisSize: MainAxisSize.min, children: actions),
        ),
        if (_hideFailed) ...[
          const SizedBox(height: 8),
          Text(
            L.of(context).timetableSaveError,
            style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
          ),
        ],
        const SizedBox(height: 16),
        _buildInfoCard(context, timeRange, dateLabel, entry),
        if (entry.details.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          _sectionCard(
            context,
            _infoRow(
              context,
              Icons.notes_rounded,
              Text(
                entry.details,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildInfoCard(
    BuildContext context,
    String timeRange,
    String dateLabel,
    ScheduleEntry entry,
  ) {
    final theme = Theme.of(context);
    final professor = entry.professor.trim();
    final room = entry.room
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .join('\n');
    return _sectionCard(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _infoRow(
            context,
            Icons.schedule_rounded,
            Wrap(
              spacing: 8,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  timeRange,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  dateLabel,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (professor.isNotEmpty) ...[
            const SizedBox(height: 10),
            _infoRow(
              context,
              Icons.person_outline_rounded,
              Text(professor, style: theme.textTheme.bodyMedium),
            ),
          ],
          if (room.isNotEmpty) ...[
            const SizedBox(height: 10),
            _infoRow(
              context,
              Icons.location_on_outlined,
              Text(room, style: theme.textTheme.bodyMedium),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionCard(BuildContext context, Widget child) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(
          alpha: isDark ? 0.06 : 0.045,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: child,
      ),
    );
  }

  Widget _infoRow(BuildContext context, IconData icon, Widget child) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Icon(
          icon,
          size: 20,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(width: 12),
      Expanded(child: child),
    ],
  );

  Widget _buildHideClassButton(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return IconButton.filledTonal(
      key: const ValueKey('hide-class-button'),
      onPressed: _hiding ? null : _hideClass,
      style: IconButton.styleFrom(
        backgroundColor: colors.onSurface.withValues(
          alpha: isDark ? 0.10 : 0.06,
        ),
        foregroundColor: colors.onSurfaceVariant,
      ),
      icon: _hiding
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.visibility_off_outlined),
      tooltip: L.of(context).scheduleEntryDetailHideClass,
    );
  }

  Widget _buildReminderButton(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final controller = _reminderController!;
    final rule = controller.ruleFor(widget.scheduleEntry);
    final paused = rule != null && controller.remindersPaused;
    final icon = paused
        ? Icons.notifications_off_outlined
        : rule == null
        ? Icons.notifications_none_outlined
        : Icons.notifications;
    final background = paused
        ? colors.tertiary.withValues(alpha: isDark ? 0.24 : 0.14)
        : rule != null
        ? colors.primary.withValues(alpha: isDark ? 0.24 : 0.12)
        : colors.onSurface.withValues(alpha: isDark ? 0.10 : 0.06);
    final foreground = paused
        ? colors.tertiary
        : rule != null
        ? colors.primary
        : colors.onSurfaceVariant;
    return IconButton.filledTonal(
      key: const ValueKey('class-reminder-button'),
      onPressed: controller.isInitialized && !_hiding
          ? () => _openReminderConfiguration(context, rule)
          : null,
      icon: Icon(icon),
      style: IconButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
      ),
      tooltip: rule == null
          ? L.of(context).classReminderTooltipAdd
          : L.of(context).classReminderTooltipEdit,
    );
  }

  Future<void> _openReminderConfiguration(
    BuildContext context,
    ClassReminderRule? existingRule,
  ) async {
    final controller = _reminderController!;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (sheetContext) => ReminderConfigurationSheet(
        existingRule: existingRule,
        onSave: (offset, scope) async {
          final result = await controller.saveReminder(
            entry: widget.scheduleEntry,
            offset: offset,
            scope: scope,
          );
          if (!sheetContext.mounted) return;
          switch (result) {
            case ReminderActivationResult.active:
            case ReminderActivationResult.ignoredPastEvent:
              return;
            case ReminderActivationResult.permissionsRequired:
              break;
          }
          final openSettings = await showDialog<bool>(
            context: sheetContext,
            builder: (dialogContext) => AlertDialog(
              title: Text(L.of(dialogContext).classReminderPermissionTitle),
              content: Text(L.of(dialogContext).classReminderPermissionMessage),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(
                    L.of(dialogContext).classReminderPermissionCancel,
                  ),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(
                    L.of(dialogContext).classReminderPermissionOpenSettings,
                  ),
                ),
              ],
            ),
          );
          if (openSettings != true) return;
          await controller.openReliablePermissionSettings();
          if (controller.permissionsGranted) {
            await controller.saveReminder(
              entry: widget.scheduleEntry,
              offset: offset,
              scope: scope,
            );
          }
        },
        onRemove: existingRule == null
            ? null
            : () => controller.removeReminder(widget.scheduleEntry),
      ),
    );
  }
}

/// Keeps the detail action(s) independent from the title's intrinsic width.
///
/// The trailing action is overlaid at the header's top-right edge while the
/// content reserves [trailingExtent] width for it.
class ScheduleEntryDetailHeaderLayout extends StatelessWidget {
  static const double _defaultTrailingExtent = 48;

  final Widget leading;
  final Widget title;
  final Widget? trailing;
  final double trailingExtent;

  const ScheduleEntryDetailHeaderLayout({
    super.key,
    required this.leading,
    required this.title,
    this.trailing,
    this.trailingExtent = _defaultTrailingExtent,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: trailing == null ? 0 : _defaultTrailingExtent,
          ),
          child: Padding(
            padding: EdgeInsets.only(
              right: trailing == null ? 0 : trailingExtent,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                leading,
                Expanded(child: title),
              ],
            ),
          ),
        ),
        if (trailing != null) Positioned(top: 0, right: 0, child: trailing!),
      ],
    );
  }
}
