import 'dart:math' as math;

import 'package:dualmate/common/ui/schedule_entry_type_mappings.dart';
import 'package:dualmate/common/ui/text_styles.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_grid.dart';
import 'package:flutter/material.dart';

typedef ScheduleEntryTapCallback = Function(ScheduleEntry entry);

class ScheduleEntryWidget extends StatelessWidget {
  final ScheduleEntry scheduleEntry;
  final ScheduleEntryTapCallback onScheduleEntryTap;
  final double? renderedWidth;
  final double? renderedHeight;
  final double elapsedFraction;
  final bool? reminderActive;
  final bool reminderPaused;

  const ScheduleEntryWidget({
    Key? key,
    required this.scheduleEntry,
    required this.onScheduleEntryTap,
    this.renderedWidth,
    this.renderedHeight,
    this.elapsedFraction = 0,
    this.reminderActive,
    this.reminderPaused = false,
  }) : assert(elapsedFraction >= 0 && elapsedFraction <= 1),
       super(key: key);

  @override
  Widget build(BuildContext context) {
    final baseColor = scheduleEntryTypeToColor(context, scheduleEntry.type);
    final textColor = baseColor.computeLuminance() > 0.179
        ? Colors.black
        : Colors.white;
    final width = renderedWidth;
    final height = renderedHeight;
    if (width != null && height != null) {
      return _buildCard(context, width, height, baseColor, textColor);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return _buildCard(
          context,
          constraints.maxWidth,
          constraints.maxHeight,
          baseColor,
          textColor,
        );
      },
    );
  }

  BoxDecoration _decoration(Color color, BorderRadius radius) {
    if (elapsedFraction == 0) {
      return BoxDecoration(color: color, borderRadius: radius);
    }
    final dimmed = Color.alphaBlend(const Color(0x33000000), color);
    if (elapsedFraction == 1) {
      return BoxDecoration(color: dimmed, borderRadius: radius);
    }
    return BoxDecoration(
      borderRadius: radius,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [dimmed, color],
        stops: [elapsedFraction, elapsedFraction],
      ),
    );
  }

  // ignore: cyclomatic-complexity
  Widget _buildCard(
    BuildContext context,
    double width,
    double height,
    Color color,
    Color textColor,
  ) {
    final isVeryCompact = height < 18 || width < 48;
    final isCompact = !isVeryCompact && (height < 34 || width < 70);
    final denseMobile = width <= 80;
    final isDense = isCompact || denseMobile || isVeryCompact;
    final borderRadius = BorderRadius.circular(ScheduleGrid.cellRadius);

    final baseStyle = textStyleScheduleEntryWidgetTitle(context)
        .copyWith(color: textColor);
    final baseFontSize = baseStyle.fontSize ?? 14.0;
    final fontSize = isVeryCompact
        ? math.max(12.5, baseFontSize - 1.0)
        : (isDense ? math.max(13.5, baseFontSize - 0.5) : baseFontSize);
    final horizontalPadding = isDense ? 1.35 : 4.0;
    final verticalPadding = isDense ? 1.2 : 3.0;

    final estimatedLineHeight = fontSize * 1.08;
    final availableTextHeight = (height - (verticalPadding * 2)).clamp(
      0.0,
      3000.0,
    );
    final lineBudget = estimatedLineHeight <= 0
        ? 1
        : (availableTextHeight / estimatedLineHeight).floor().clamp(1, 12);
    final maxLines = isDense ? lineBudget.clamp(1, 8) : lineBudget;

    final textStyle = baseStyle.copyWith(
      fontSize: fontSize,
      fontWeight: isDense ? FontWeight.w500 : baseStyle.fontWeight,
      height: 1.08,
    );

    final overflow = isDense ? TextOverflow.clip : TextOverflow.ellipsis;

    final hasReminder = reminderActive ?? false;
    final isReminderPaused = hasReminder && reminderPaused;

    return Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: _decoration(color, borderRadius),
        child: InkWell(
          borderRadius: borderRadius,
          onTap: () {
            onScheduleEntryTap(scheduleEntry);
          },
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: verticalPadding,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    scheduleEntry.title,
                    maxLines: maxLines,
                    softWrap: true,
                    overflow: overflow,
                    textAlign: TextAlign.left,
                    style: textStyle,
                  ),
                ),
                if (hasReminder && width >= 44)
                  Padding(
                    padding: const EdgeInsets.only(left: 1, top: 1),
                    child: Icon(
                      isReminderPaused
                          ? Icons.notifications_off_outlined
                          : Icons.notifications,
                      size: isDense ? 11 : 13,
                      color: textColor.withValues(
                        alpha: isReminderPaused ? 0.7 : 0.95,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
