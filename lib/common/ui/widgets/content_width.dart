import 'package:flutter/material.dart';

/// Keeps lists and controls at a readable width on tablets and foldables.
class ContentWidth extends StatelessWidget {
  static const double max = 760;

  final Widget child;

  const ContentWidth({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: max),
      child: child,
    ),
  );
}
