import 'package:flutter/material.dart';

///
/// Provides a base class for a simple help dialog with title and content.
/// Deriving classes only need to implement the title() and content() methods
///
abstract class HelpDialog {
  Future show(BuildContext context) async {
    await showDialog(
      context: context,
      builder: dialogBuilder,
    );
  }

  Widget dialogBuilder(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.help_outline_rounded),
      title: Text(title(context)),
      content: Text(
        content(context),
        style: Theme.of(context).textTheme.bodyMedium ??
            Theme.of(context).textTheme.bodySmall,
      ),
      actions: [
        FilledButton.tonal(
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
          onPressed: () {
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }

  String title(BuildContext context);

  String content(BuildContext context);
}
