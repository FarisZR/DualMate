import 'package:flutter/material.dart';

/// Adjacent controls move one available day or week at a time.
class PeriodButtons extends StatelessWidget {
  const PeriodButtons({
    super.key,
    required this.previousLabel,
    required this.nextLabel,
    required this.onPrevious,
    required this.onNext,
  });
  final String previousLabel;
  final String nextLabel;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    const outer = Radius.circular(24);
    const inner = Radius.circular(6);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final back in [true, false]) ...[
          if (!back) const SizedBox(width: 2),
          IconButton.filledTonal(
            tooltip: back ? previousLabel : nextLabel,
            onPressed: back ? onPrevious : onNext,
            style: IconButton.styleFrom(
              minimumSize: const Size(48, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.horizontal(
                  left: back ? outer : inner,
                  right: back ? inner : outer,
                ),
              ),
            ),
            icon: Icon(back ? Icons.chevron_left : Icons.chevron_right),
          ),
        ],
      ],
    );
  }
}
