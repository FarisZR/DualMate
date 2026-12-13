import 'package:dualmate/canteen/ui/canteen_navigation_entry.dart';
import 'package:dualmate/date_management/ui/date_management_navigation_entry.dart';
import 'package:dualmate/dualis/ui/dualis_navigation_entry.dart';
import 'package:dualmate/schedule/ui/schedule_navigation_entry.dart';
import 'package:dualmate/ui/navigation/navigation_entry.dart';

final List<NavigationEntry> navigationEntries = [
  ScheduleNavigationEntry(),
  CanteenNavigationEntry(),
  DualisNavigationEntry(),
  DateManagementNavigationEntry(),
];
