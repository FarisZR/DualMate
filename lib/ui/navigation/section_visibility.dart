import 'package:flutter/widgets.dart';

/// Whether the enclosing main section is the one the user is looking at.
class SectionVisibility extends InheritedWidget {
  final bool active;

  const SectionVisibility({
    super.key,
    required this.active,
    required super.child,
  });

  /// Pages shown outside [MainPage] count as visible.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SectionVisibility>()?.active ??
      true;

  @override
  bool updateShouldNotify(SectionVisibility oldWidget) =>
      active != oldWidget.active;
}
