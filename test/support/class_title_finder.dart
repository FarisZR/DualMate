import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Finds a class in the week grid, also when a narrow card hyphenates its name.
Finder findClassTitle(String title) => find.byWidgetPredicate(
  (widget) => widget is Text && (widget.semanticsLabel ?? widget.data) == title,
  description: 'class titled "$title"',
);
