import 'package:dualmate/canteen/business/canteen_location_service.dart';
import 'package:dualmate/canteen/data/canteen_meal_repository.dart';
import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/model/meal_type.dart';
import 'package:dualmate/common/appstart/performance_fixture_mode.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/dualis/service/fake_account_dualis_scraper_decorator.dart';
import 'package:dualmate/native/ios/campus_bridge.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:kiwi/kiwi.dart';

/// Simulator-only entry point. The production app never imports this file.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kDebugMode || !isPerformanceFixtureMode)
    throw StateError('Expected offline debug build');
  await startCampusBridge(prepareFixtures: seedCampus);
}

Future<void> seedCampus() async {
  final c = KiwiContainer();
  final preferences = c.resolve<PreferencesProvider>();
  await preferences.storeDualisCredentials(
    Credentials(
      FakeAccountDualisScraperDecorator.demoUsername,
      FakeAccountDualisScraperDecorator.demoPassword,
    ),
  );
  await preferences.setIsFirstStart(false);
  final sources = c.resolve<ScheduleSourceProvider>();
  sources.usePerformanceFixtureSource(
    _CampusSchedule(sources.currentSourceIdentity),
  );
  final start = toStartOfWeek(DateTime.now());
  await c.resolve<ScheduleProvider>().getUpdatedSchedule(
    addDays(start, -7),
    addDays(start, 56),
    CancellationToken(),
  );
  final location = await c.resolve<CanteenLocationService>().readSelection();
  for (final monday in [addDays(start, -7), start, addDays(start, 7)]) {
    await c.resolve<CanteenMealRepository>().replaceWeek(
      monday,
      addDays(monday, 7),
      location.revision,
      [
        for (int i = 0; i < 5; i++) ...[
          Meal(
            date: addDays(monday, i),
            name: 'Kichererbsencurry mit Basmatireis und frischem Koriander',
            category: 'Linie 1',
            price: 3.2,
            notes: ['Senf', 'Sellerie'],
            mealTypes: [MealType.vegan],
          ),
          Meal(
            date: addDays(monday, i),
            name: 'Käsespätzle mit Röstzwiebeln und Salat',
            category: 'Linie 2',
            price: 3.8,
            notes: ['Weizen', 'Milch/Laktose', 'Eier'],
            mealTypes: [MealType.vegetarian],
          ),
          Meal(
            date: addDays(monday, i),
            name: 'Hähnchenbrust mit Ofengemüse',
            category: 'Grill',
            price: 4.5,
            notes: ['Senf'],
            mealTypes: [MealType.poultry],
          ),
        ],
      ],
    );
  }
}

class _CampusSchedule extends ScheduleSource {
  final String id;
  _CampusSchedule(this.id);
  @override
  bool canQuery() => true;
  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? cancellationToken,
  ]) async {
    final today = toStartOfDay(DateTime.now());
    final schedule = Schedule();
    void add(
      int offset,
      int hour,
      int minute,
      String title,
      String room,
      String professor,
      ScheduleEntryType type,
    ) {
      final start = addDays(today, offset).copyWith(hour: hour, minute: minute);
      if (start.isBefore(from) || !start.isBefore(to)) return;
      schedule.addEntry(
        ScheduleEntry(
          start: start,
          end: start.add(const Duration(minutes: 90)),
          title: title,
          room: room,
          professor: professor,
          details: 'TINF25B5',
          type: type,
          sourceIdentity: id,
        ),
      );
    }

    for (int i = -14; i < 22; i++) {
      final day = addDays(today, i).weekday;
      if (day > DateTime.friday) continue;
      if (day == DateTime.monday || day == DateTime.thursday) {
        add(
          i,
          8,
          15,
          'Software Engineering',
          'B 2.14',
          'Prof. A. Weber',
          ScheduleEntryType.Class,
        );
      }
      if (day == DateTime.tuesday || day == DateTime.friday) {
        add(
          i,
          9,
          0,
          'Datenbanken',
          'Labor 3',
          'Dr. L. Roth',
          ScheduleEntryType.Class,
        );
        add(
          i,
          11,
          0,
          'Rechnernetze',
          'D 1.04',
          'Dr. I. Kern',
          ScheduleEntryType.Class,
        );
      } else {
        add(
          i,
          10,
          15,
          'Mathematik II',
          'B 2.14',
          'Prof. J. Wolf',
          ScheduleEntryType.Class,
        );
      }
      if (day.isOdd && day != DateTime.friday) {
        add(
          i,
          13,
          0,
          'Projektseminar',
          'A 1.06',
          'Prof. M. Hahn',
          ScheduleEntryType.SpecialEvent,
        );
      } else if (day.isEven) {
        add(
          i,
          14,
          15,
          'Informatik',
          'C 1.01',
          'Dr. K. Klein',
          ScheduleEntryType.Class,
        );
      }
    }
    add(
      2,
      16,
      30,
      'Web Engineering',
      'Audimax',
      'Prof. S. Braun',
      ScheduleEntryType.Exam,
    );
    add(
      8,
      9,
      0,
      'Rechnernetze',
      'D 1.04',
      'Dr. I. Kern',
      ScheduleEntryType.Exam,
    );
    add(
      24,
      10,
      0,
      'Mathematik II',
      'Audimax',
      'Prof. J. Wolf',
      ScheduleEntryType.Exam,
    );
    return ScheduleQueryResult(schedule, const []);
  }
}
