import 'package:flutter/foundation.dart';
import 'package:dualmate/canteen/ui/canteen_navigation_entry.dart';
import 'package:dualmate/date_management/ui/date_management_navigation_entry.dart';
import 'package:dualmate/dualis/ui/dualis_navigation_entry.dart';
import 'package:dualmate/schedule/ui/schedule_navigation_entry.dart';
import 'package:dualmate/ui/main_page.dart';
import 'package:dualmate/ui/navigation/navigation_entry.dart';
import 'package:dualmate/ui/onboarding/onboarding_page.dart';
import 'package:dualmate/ui/settings/settings_page.dart';
import 'package:flutter/material.dart';

final List<NavigationEntry> navigationEntries = [
  ScheduleNavigationEntry(),
  CanteenNavigationEntry(),
  DualisNavigationEntry(),
  DateManagementNavigationEntry(),
];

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
      target = const MainPage();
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
