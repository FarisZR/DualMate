import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/schedule_entry_type_mappings.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/reminders/class_reminder.dart';
import 'package:dualmate/schedule/reminders/class_reminder_controller.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/reminder_configuration_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:kiwi/kiwi.dart';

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

  /// Target settle state for a released [size]: standard or fully expanded.
  double _targetForSize(double size) {
    return size < _expandThreshold ? _initialChildSize : _maxChildSize;
  }

  bool _isAtSnap(double size) {
    return (size - _minChildSize).abs() <= _stateTolerance ||
        (size - _initialChildSize).abs() <= _stateTolerance ||
        (size - _maxChildSize).abs() <= _stateTolerance;
  }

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
    // user interrupts the snap (AnimationController.stop() cancels the ticker,
    // leaving the primary TickerFuture pending), so we cannot rely on awaiting
    // it to clear the guard. The guard is cleared from cancellation-safe
    // paths instead: when the sheet arrives at a state (_onSizeChanged) or
    // when a new drag starts (ScrollStartNotification in build).
    _controller.animateTo(target, duration: _snapDuration, curve: _snapCurve);
  }

  // Fire-and-forget: haptics are a best-effort enhancement and must never
  // block or break the snap animation (e.g. when the platform call fails or
  // no handler is available, such as in tests without a mock channel).
  void _triggerHaptic() {
    HapticFeedback.selectionClick().catchError((Object _) {});
  }

  Future<void> _hideClass() async {
    final onHideClass = widget.onHideClass;
    if (_hiding || onHideClass == null) return;
    setState(() => _hiding = true);
    try {
      final hidden = await onHideClass();
      if (hidden && mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) {
        setState(() => _hiding = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        // When the user takes over mid-snap, Flutter cancels the running
        // animateTo, so clear the guard here — otherwise the (never-completing)
        // snap would leave it stuck and block all later snaps.
        if (notification is ScrollStartNotification &&
            notification.depth == 0) {
          _isSnapping = false;
        }
        // ScrollEndNotification fires when the user lifts their finger. Defer
        // the snap to a post-frame callback so it runs after the scrollable's
        // own ballistic activity has started; animateTo() then cancels it.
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
        builder: (context, scrollController) {
          final hasHideAction = widget.onHideClass != null;
          final scrollContent = SingleChildScrollView(
            controller: scrollController,
            child: SafeArea(
              top: false,
              bottom: !hasHideAction,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  24,
                  12,
                  24,
                  hasHideAction ? 16 : 24,
                ),
                child: _buildContent(context),
              ),
            ),
          );
          if (!hasHideAction) {
            return ColoredBox(
              color: Theme.of(context).colorScheme.surface,
              child: scrollContent,
            );
          }
          return ColoredBox(
            color: Theme.of(context).colorScheme.surface,
            child: Column(
              children: [
                Expanded(child: scrollContent),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                    child: _buildHideClassButton(context),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entry = widget.scheduleEntry;
    final locale = L.of(context).locale.languageCode;
    final timeFormatter = DateFormat.Hm(locale);
    final timeRange =
        '${timeFormatter.format(entry.start)} – ${timeFormatter.format(entry.end)}';
    final dateLabel = DateFormat.MMMEd(locale).format(entry.start);
    final typeString = scheduleEntryTypeToReadableString(context, entry.type);
    final entryColor = scheduleEntryTypeToColor(context, entry.type);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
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
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (typeString.isNotEmpty) ...[
                _EntryTypePill(label: typeString, accentColor: entryColor),
                const SizedBox(height: 8),
              ],
              Text(
                entry.title,
                softWrap: true,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ],
          ),
          trailing: _reminderController == null
              ? null
              : _buildReminderButton(context),
        ),
        const SizedBox(height: 16),
        _DetailInfoCard(
          timeRange: timeRange,
          dateLabel: dateLabel,
          professor: entry.professor.trim(),
          room: entry.room.trim(),
        ),
        if (entry.details.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          _DetailSectionContainer(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.notes_rounded,
                  size: 20,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    entry.details,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildHideClassButton(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return FilledButton.tonalIcon(
      key: const ValueKey('hide-class-button'),
      onPressed: _hiding ? null : _hideClass,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: const StadiumBorder(),
        backgroundColor: colors.onSurface.withValues(
          alpha: isDark ? 0.10 : 0.07,
        ),
        foregroundColor: colors.onSurface,
        elevation: 0,
      ),
      icon: _hiding
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.visibility_off_outlined),
      label: Text(L.of(context).scheduleEntryDetailHideClass),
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
    final backgroundColor = paused
        ? colors.tertiary.withValues(alpha: isDark ? 0.24 : 0.14)
        : rule != null
        ? colors.primary.withValues(alpha: isDark ? 0.24 : 0.12)
        : colors.onSurface.withValues(alpha: isDark ? 0.10 : 0.06);
    final foregroundColor = paused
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
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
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
              return;
            case ReminderActivationResult.ignoredPastEvent:
              // The configuration sheet closes after this callback. Past
              // events intentionally need no additional message.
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

class _EntryTypePill extends StatelessWidget {
  final String label;
  final Color accentColor;

  const _EntryTypePill({required this.label, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: accentColor.withValues(alpha: isDark ? 0.24 : 0.15),
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: accentColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailInfoCard extends StatelessWidget {
  final String timeRange;
  final String dateLabel;
  final String professor;
  final String room;

  const _DetailInfoCard({
    required this.timeRange,
    required this.dateLabel,
    required this.professor,
    required this.room,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return _DetailSectionContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InfoRow(
            icon: Icons.schedule_rounded,
            child: Wrap(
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
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (professor.isNotEmpty) ...[
            const SizedBox(height: 10),
            _InfoRow(
              icon: Icons.person_outline_rounded,
              child: Text(professor, style: theme.textTheme.bodyMedium),
            ),
          ],
          if (room.isNotEmpty) ...[
            const SizedBox(height: 10),
            _InfoRow(
              icon: Icons.location_on_outlined,
              child: Text(
                room.replaceAll(',', '\n'),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final Widget child;

  const _InfoRow({required this.icon, required this.child});

  @override
  Widget build(BuildContext context) {
    return Row(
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
  }
}

class _DetailSectionContainer extends StatelessWidget {
  final Widget child;

  const _DetailSectionContainer({required this.child});

  @override
  Widget build(BuildContext context) {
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
}

/// Keeps the detail action independent from the title's intrinsic width.
///
/// The trailing action is overlaid at the header's top-right edge while the
/// content reserves one Material touch-target width for it.
class ScheduleEntryDetailHeaderLayout extends StatelessWidget {
  static const double _trailingExtent = 48;

  final Widget leading;
  final Widget title;
  final Widget? trailing;

  const ScheduleEntryDetailHeaderLayout({
    super.key,
    required this.leading,
    required this.title,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Padding(
          padding: EdgeInsets.only(
            right: trailing == null ? 0 : _trailingExtent,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              leading,
              Expanded(child: title),
            ],
          ),
        ),
        if (trailing != null) Positioned(top: 0, right: 0, child: trailing!),
      ],
    );
  }
}
