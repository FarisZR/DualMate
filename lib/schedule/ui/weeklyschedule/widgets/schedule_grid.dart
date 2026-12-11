import 'package:flutter/material.dart';

/// Paints a soft Material 3 rounded-cell schedule matrix instead of sharp lines.
class ScheduleGrid extends StatelessWidget {
  static const double cellGap = 2.0;
  static const double cellRadius = 8.0;

  final double fromHour;
  final double toHour;
  final double timeLabelsWidth;
  final double dateLabelsHeight;
  final int columns;
  final Color cellColor;

  const ScheduleGrid(
    this.fromHour,
    this.toHour,
    this.timeLabelsWidth,
    this.dateLabelsHeight,
    this.columns,
    this.cellColor, {
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: const ValueKey<String>('schedule-grid-cells'),
      child: CustomPaint(
        painter: ScheduleGridCellsPainter(
          fromHour,
          toHour,
          timeLabelsWidth,
          dateLabelsHeight,
          columns,
          cellColor,
        ),
      ),
    );
  }
}

class ScheduleGridCellsPainter extends CustomPainter {
  static const Radius _cellRadius = Radius.circular(ScheduleGrid.cellRadius);

  final double fromHour;
  final double toHour;
  final double timeLabelsWidth;
  final double dateLabelsHeight;
  final int columns;
  final Color cellColor;

  ScheduleGridCellsPainter(
    this.fromHour,
    this.toHour,
    this.timeLabelsWidth,
    this.dateLabelsHeight,
    this.columns,
    this.cellColor,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final visibleHours = toHour - fromHour;
    if (visibleHours <= 0 || columns <= 0) return;

    final gridWidth = size.width - timeLabelsWidth;
    final gridHeight = size.height - dateLabelsHeight;
    if (gridWidth <= 0 || gridHeight <= 0) return;

    final colWidth = gridWidth / columns;
    final hourHeight = gridHeight / visibleHours;
    const halfGap = ScheduleGrid.cellGap / 2;
    final paint = Paint()..color = cellColor;

    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(timeLabelsWidth, dateLabelsHeight, gridWidth, gridHeight),
    );

    final firstHour = fromHour.floor();
    final lastHour = toHour.ceil();
    for (var hour = firstHour; hour < lastHour; hour++) {
      final top = dateLabelsHeight + (hour - fromHour) * hourHeight + halfGap;
      final bottom =
          dateLabelsHeight + (hour + 1 - fromHour) * hourHeight - halfGap;
      if (bottom <= top) continue;
      for (var col = 0; col < columns; col++) {
        final left = timeLabelsWidth + col * colWidth + halfGap;
        final right = timeLabelsWidth + (col + 1) * colWidth - halfGap;
        if (right <= left) continue;
        canvas.drawRRect(
          RRect.fromLTRBR(left, top, right, bottom, _cellRadius),
          paint,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ScheduleGridCellsPainter oldDelegate) {
    return fromHour != oldDelegate.fromHour ||
        toHour != oldDelegate.toHour ||
        timeLabelsWidth != oldDelegate.timeLabelsWidth ||
        dateLabelsHeight != oldDelegate.dateLabelsHeight ||
        columns != oldDelegate.columns ||
        cellColor != oldDelegate.cellColor;
  }
}
