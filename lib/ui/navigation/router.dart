import 'package:flutter/foundation.dart';
import 'package:dualmate/ui/main_page.dart';
import 'package:dualmate/ui/navigation/navigation_entries.dart';
import 'package:dualmate/ui/onboarding/onboarding_page.dart';
import 'package:dualmate/ui/settings/settings_page.dart';
import 'package:flutter/material.dart';

Route<dynamic> generateRoute(RouteSettings settings) {
  if (kDebugMode) {
    debugPrint("=== === === === === === Navigating to: ${settings.name}");
  }
  Widget target;

  switch (settings.name) {
    case "onboarding":
      target = const OnboardingPage();
      break;
    case "main":
      target = MainPage(entries: navigationEntries);
      break;
    case "settings":
      target = SettingsPage();
      break;
    default:
      if (kDebugMode) {
        debugPrint("Failed to navigate to: ${settings.name ?? ""}");
      }
      target = Container();
  }

  return MaterialPageRoute(builder: (_) => target, settings: settings);
}
