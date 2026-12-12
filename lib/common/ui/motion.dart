import 'package:flutter/material.dart';

bool motionEnabled(BuildContext context) =>
    !MediaQuery.disableAnimationsOf(context) &&
    TickerMode.valuesOf(context).enabled;

Duration contentTransitionDuration(BuildContext context) =>
    motionEnabled(context) ? kThemeAnimationDuration : Duration.zero;
