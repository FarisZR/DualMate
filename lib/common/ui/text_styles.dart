import 'package:flutter/material.dart';

TextStyle? sectionTitleStyle(BuildContext context) =>
    Theme.of(context).textTheme.titleLarge
        ?.copyWith(fontWeight: FontWeight.w600);

TextStyle textStyleScheduleEntryWidgetTitle(BuildContext context) =>
    (Theme.of(context).textTheme.bodyLarge ?? const TextStyle()).copyWith(
      fontWeight: FontWeight.normal,
    );

TextStyle textStyleScheduleWidgetColumnTitleDay(BuildContext context) =>
    (Theme.of(context).textTheme.titleSmall ?? const TextStyle()).copyWith(
      fontWeight: FontWeight.w300,
    );
