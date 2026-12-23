import 'package:dualmate/common/ui/text_styles.dart';
import 'package:flutter/material.dart';

/// Padding of a sheet's content below the drag handle.
const EdgeInsets sheetPadding = EdgeInsets.fromLTRB(20, 0, 20, 20);

/// Cards inside a sheet, one step above the sheet itself.
Color sheetCardColor(BuildContext context) =>
    Theme.of(context).colorScheme.surfaceContainerHigh;

/// Opens a modal sheet with the app's shared shape, handle and safe areas.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  builder: builder,
);

class SheetTitle extends StatelessWidget {
  final String text;

  const SheetTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: sectionTitleStyle(context)),
  );
}

/// The Material drag handle for sheets that draw it inside their content.
class SheetDragHandle extends StatelessWidget {
  const SheetDragHandle({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 32,
      height: 4,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );
}
