import 'package:flutter/widgets.dart';

/// Top-bar actions forwarded by the main page to sections that own their AppBar.
class MainBarScope extends InheritedWidget {
  final List<Widget> actions;
  const MainBarScope({super.key, required this.actions, required super.child});
  static MainBarScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MainBarScope>();
  @override
  bool updateShouldNotify(MainBarScope oldWidget) => true;
}
