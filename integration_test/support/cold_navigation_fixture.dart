import 'package:dualmate/canteen/data/canteen_meal_entity.dart';
import 'package:dualmate/canteen/data/canteen_meal_repository.dart';
import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/model/meal_type.dart';
import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/data/preferences/preferences_access.dart';
import 'package:dualmate/common/data/preferences/secure_storage_access.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/dualis/service/fake_account_dualis_scraper_decorator.dart';
import 'package:dualmate/schedule/data/schedule_entry_entity.dart';
import 'package:dualmate/schedule/data/schedule_query_information_entity.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';
import 'package:dualmate/schedule/business/schedule_source_identity.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_information.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

/// Seeds data that resembles an actively used app without accessing a service.
///
/// The fixture intentionally uses the same repositories as production. The
/// profile run therefore measures cache reads and visible widget construction,
/// not a mock implementation or changing network response.
class ColdNavigationFixture {
  static const String scheduleSourceUrl =
      'https://rapla.dhbw-karlsruhe.de/rapla?'
      'page=calendar&user=strand&file=TINF25B5';
  static const String firstRaplaEventTitle = 'Fixture examination 01';
  static const String firstCanteenMealName = 'Fixture seasonal bowl 01';
  static const String firstScheduleEntryTitle = 'Fixture software engineering';
  static const String additionalTimetableId = 'ical:customization-fixture-b6';
  static String customizationModule(int index) =>
      'Module ${index.toString().padLeft(3, '0')} — Software Engineering';

  final DateTime currentWeekStart;
  final DateTime tallWeekStart;
  final DateTime intermediateWeekStart;
  final DateTime databaseCachedWeekStart;
  final DateTime refreshRequiredWeekStart;

  const ColdNavigationFixture({
    required this.currentWeekStart,
    required this.tallWeekStart,
    required this.intermediateWeekStart,
    required this.databaseCachedWeekStart,
    required this.refreshRequiredWeekStart,
  });

  /// Two source namespaces and 160 cached modules, prepared before app startup.
  /// Keep one lesson in the visible week so the real timetable opens normally;
  /// the remaining modules live in later cached weeks and stay cheap to render.
  Future<void> prepareCustomization({bool preserveSchedule = false}) async {
    final database = DatabaseAccess();
    final preferences = PreferencesProvider(
      PreferencesAccess(),
      SecureStorageAccess(),
    );
    final repository = TimetableRepository(database, preferences);
    if (preserveSchedule) await repository.load();
    final sources = [
      TimetableConfiguration(
        id: ScheduleSourceIdentity.create(
          ScheduleSourceType.Rapla,
          scheduleSourceUrl,
        ),
        label: 'B4',
        type: ScheduleSourceType.Rapla,
        value: scheduleSourceUrl,
        includeAll: true,
      ),
      TimetableConfiguration(
        id: additionalTimetableId,
        label: 'B6',
        type: ScheduleSourceType.Ical,
        value: 'https://example.com/customization-b6.ics',
      ),
    ];
    await repository.save(sources);
    final now = DateTime.now();
    final coveredWeeks = preserveSchedule
        ? [
            for (var offset = -1; offset < 17; offset++)
              currentWeekStart.add(Duration(days: offset * 7)),
          ].where((week) => week != refreshRequiredWeekStart)
        : [currentWeekStart];
    await _writeCachedSchedule(
      database,
      clearEntries: !preserveSchedule,
      coverage: [
        for (final week in coveredWeeks)
          ScheduleQueryInformation(week, toNextWeek(week), now),
      ],
      entries: [
        for (var sourceIndex = 0; sourceIndex < sources.length; sourceIndex++)
          for (var index = 0; index < 80; index++)
            ScheduleEntry(
              sourceIdentity: sources[sourceIndex].id,
              title: sourceIndex == 0 && index == 0
                  ? firstScheduleEntryTitle
                  : customizationModule(index),
              start: currentWeekStart.add(
                Duration(
                  days: sourceIndex == 0 && index == 0 ? 1 : 35 + index ~/ 8,
                  hours: 9 + index % 8,
                ),
              ),
              end: currentWeekStart.add(
                Duration(
                  days: sourceIndex == 0 && index == 0 ? 1 : 35 + index ~/ 8,
                  hours: 10 + index % 8,
                ),
              ),
              details: '',
              professor: 'Prof. Fixture',
              room: 'H 101',
              type: ScheduleEntryType.Class,
            ),
      ],
    );
  }

  static Future<ColdNavigationFixture> prepare() async {
    final now = DateTime.now();
    final currentWeekStart = toStartOfDay(toDayOfWeek(now, DateTime.monday));
    final tallWeekStart = toNextWeek(currentWeekStart);
    final intermediateWeekStart = toNextWeek(tallWeekStart);
    final databaseCachedWeekStart = toNextWeek(intermediateWeekStart);
    final refreshRequiredWeekStart = toNextWeek(databaseCachedWeekStart);

    SharedPreferences.setMockInitialValues(<String, Object>{
      PreferencesProvider.IsFirstStartKey: false,
      PreferencesProvider.ScheduleSourceType: ScheduleSourceType.Rapla.index,
      PreferencesProvider.RaplaUrlKey: scheduleSourceUrl,
      PreferencesProvider.UseDhMineForDates: false,
      PreferencesProvider.DontShowRateNowDialog: true,
      PreferencesProvider.DidShowWidgetHelpDialog: true,
      PreferencesProvider.DualisStoreCredentials: true,
      PreferencesProvider.DualisLastRefreshAt: 0,
      PreferencesProvider.SelectedCanteenLocationId:
          CanteenLocations.karlsruheId,
      PreferencesProvider.CachedCanteenLocationId: CanteenLocations.karlsruheId,
    });

    final database = DatabaseAccess();
    await database.transaction((tx) async {
      await tx.delete('TimetableModuleSelections');
      await tx.delete('TimetableSources');
      await tx.delete('TimetableConfigurationState');
    });
    await Future.wait(<Future<void>>[
      _seedSchedule(
        database,
        currentWeekStart: currentWeekStart,
        tallWeekStart: tallWeekStart,
        databaseCachedWeekStart: databaseCachedWeekStart,
        refreshRequiredWeekStart: refreshRequiredWeekStart,
      ),
      _seedCanteen(database, currentWeekStart),
      _seedDualisCredentials(),
    ]);

    return ColdNavigationFixture(
      currentWeekStart: currentWeekStart,
      tallWeekStart: tallWeekStart,
      intermediateWeekStart: intermediateWeekStart,
      databaseCachedWeekStart: databaseCachedWeekStart,
      refreshRequiredWeekStart: refreshRequiredWeekStart,
    );
  }

  static Future<void> _seedSchedule(
    DatabaseAccess database, {
    required DateTime currentWeekStart,
    required DateTime tallWeekStart,
    required DateTime databaseCachedWeekStart,
    required DateTime refreshRequiredWeekStart,
  }) async {
    final weekStarts = List<DateTime>.generate(
      18,
      (offset) => currentWeekStart.add(Duration(days: (offset - 1) * 7)),
    ).where((weekStart) => weekStart != refreshRequiredWeekStart);
    final queryTime = DateTime.now();

    await _writeCachedSchedule(
      database,
      clearEntries: true,
      clearCoverage: true,
      entries: [
        for (final weekStart in weekStarts)
          ..._buildWeekEntries(weekStart, tall: weekStart == tallWeekStart),
      ],
      coverage: [
        for (final weekStart in weekStarts)
          ScheduleQueryInformation(weekStart, toNextWeek(weekStart), queryTime),
      ],
    );
  }

  /// Writes rows as earlier refreshes would have left them in the database.
  static Future<void> _writeCachedSchedule(
    DatabaseAccess database, {
    required bool clearEntries,
    bool clearCoverage = false,
    required List<ScheduleEntry> entries,
    required List<ScheduleQueryInformation> coverage,
  }) {
    return database.transaction((tx) async {
      if (clearEntries) await tx.delete(ScheduleEntryEntity.tableName());
      if (clearCoverage) {
        await tx.delete(ScheduleQueryInformationEntity.tableName());
      }
      final batch = tx.batch();
      for (final entry in entries) {
        batch.insert(
          ScheduleEntryEntity.tableName(),
          ScheduleEntryEntity.fromModel(entry).toMap()..remove('id'),
        );
      }
      for (final window in coverage) {
        batch.insert(
          ScheduleQueryInformationEntity.tableName(),
          ScheduleQueryInformationEntity.fromModel(window).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  static List<ScheduleEntry> _buildWeekEntries(
    DateTime weekStart, {
    required bool tall,
  }) {
    final entries = <ScheduleEntry>[];
    final days = tall ? 5 : 3;
    final lessonsPerDay = tall ? 4 : 2;

    for (var day = 0; day < days; day++) {
      for (var lesson = 0; lesson < lessonsPerDay; lesson++) {
        final startHour = tall ? 7 + lesson * 3 : 9 + lesson * 2;
        final start = weekStart.add(Duration(days: day, hours: startHour));
        entries.add(
          ScheduleEntry(
            start: start,
            end: start.add(const Duration(hours: 2)),
            title: lesson == 0
                ? firstScheduleEntryTitle
                : 'Fixture course ${day + 1}-${lesson + 1}',
            details: 'Practical lecture with a realistic cached workload',
            professor: lesson.isEven ? 'Prof. Mustermann' : 'Prof. Beispiel',
            room: lesson.isEven ? 'H 101' : 'H 204',
            type: ScheduleEntryType.Class,
          ),
        );
      }
    }

    for (var index = 0; index < 4; index++) {
      final eventStart = weekStart.add(Duration(days: index + 1, hours: 10));
      entries.add(
        ScheduleEntry(
          start: eventStart,
          end: eventStart.add(const Duration(hours: 2)),
          title: tall && index == 0
              ? firstRaplaEventTitle
              : 'Fixture academic event ${weekStart.millisecondsSinceEpoch}-$index',
          details: 'Locally cached important event for Dates profiling.',
          professor: index.isEven ? 'Prof. Beispiel' : '',
          room: 'Campus Karlsruhe',
          type: switch (index % 3) {
            0 => ScheduleEntryType.Exam,
            1 => ScheduleEntryType.SpecialEvent,
            _ => ScheduleEntryType.PublicHoliday,
          },
        ),
      );
    }
    return entries;
  }

  static Future<void> _seedCanteen(
    DatabaseAccess database,
    DateTime currentWeekStart,
  ) async {
    final meals = CanteenMealRepository(database);
    await database.transaction((tx) async {
      await tx.delete('CanteenCacheState');
      await tx.delete(CanteenMealEntity.tableName());
    });
    final selection = await meals.initializeLocation(
      CanteenLocations.karlsruheId,
      CanteenLocations.karlsruheId,
    );

    final allMeals = <Meal>[];
    for (var weekOffset = -1; weekOffset <= 1; weekOffset++) {
      final weekStart = currentWeekStart.add(Duration(days: weekOffset * 7));
      for (var day = 0; day < 5; day++) {
        final date = weekStart.add(Duration(days: day));
        final mealCount = 2 + ((day + weekOffset + 5) % 5);
        for (var mealIndex = 0; mealIndex < mealCount; mealIndex++) {
          allMeals.add(
            Meal(
              date: date,
              name: weekOffset == 0 && day == 0 && mealIndex == 0
                  ? firstCanteenMealName
                  : 'Fixture meal ${weekOffset + 2}-${day + 1}-${mealIndex + 1}',
              category: mealIndex.isEven ? 'Menu' : 'Vegetarian',
              price: 2.5 + mealIndex * 0.35,
              notes: const <String>[
                'Allergens and nutrition details are available on request.',
              ],
              mealTypes: <MealType>[
                mealIndex.isEven ? MealType.vegetarian : MealType.healthy,
              ],
            ),
          );
        }
      }
    }
    await meals.replaceWeek(
      currentWeekStart.subtract(const Duration(days: 7)),
      currentWeekStart.add(const Duration(days: 14)),
      selection.revision,
      allMeals,
    );
  }

  static Future<void> _seedDualisCredentials() async {
    const storage = FlutterSecureStorage();
    await storage.write(
      key: PreferencesProvider.DualisUsername,
      value: FakeAccountDualisScraperDecorator.demoUsername,
    );
    await storage.write(
      key: PreferencesProvider.DualisPassword,
      value: FakeAccountDualisScraperDecorator.demoPassword,
    );
  }
}
