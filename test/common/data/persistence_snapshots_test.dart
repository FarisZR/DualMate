import 'package:dualmate/canteen/data/canteen_meal_entity.dart';
import 'package:dualmate/canteen/data/canteen_meal_repository.dart';
import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/date_management/data/date_entry_repository.dart';
import 'package:dualmate/date_management/model/date_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late DatabaseAccess database;

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    db = await DatabaseAccess.open(
      inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    database = DatabaseAccess(database: db);
  });
  tearDown(() => db.close());

  test('dates replacement rolls back and preserves other feeds', () async {
    final repository = DateEntryRepository(database);
    final date = DateTime(2026, 11, 27);
    DateEntry entry(String description, {String feed = 'test'}) => DateEntry(
      description: description,
      year: '2026',
      comment: '',
      databaseName: feed,
      start: date,
      end: date,
      room: '',
    );
    await repository.replaceDateEntries('test', '2026', [entry('original')]);
    await repository.replaceDateEntries('other', '2026', [
      entry('other feed', feed: 'other'),
    ]);
    await db.execute("""
      CREATE TRIGGER reject_date BEFORE INSERT ON DateEntries
      WHEN NEW.description = 'fail'
      BEGIN SELECT RAISE(ABORT, 'test rejection'); END
    """);

    await expectLater(
      repository.replaceDateEntries('test', '2026', [
        entry('valid first'),
        entry('fail'),
      ]),
      throwsA(isA<DatabaseException>()),
    );

    expect(
      (await repository.queryAllDateEntries('test', '2026')).single.description,
      'original',
    );
    expect(
      (await repository.queryAllDateEntries(
        'other',
        '2026',
      )).single.description,
      'other feed',
    );
    await repository.replaceDateEntries('test', '2026', []);
    expect(await repository.queryAllDateEntries('test', '2026'), isEmpty);
  });

  test(
    'canteen switch preserves a known cache and rejects an obsolete write',
    () async {
      final repository = CanteenMealRepository(database);
      final backgroundRepository = CanteenMealRepository(database);
      final first = CanteenLocations.defaultLocation.id;
      const second = 'mannheim_mensaria_metropol';
      final start = DateTime(2026, 11, 23);
      final end = DateTime(2026, 11, 28);
      Meal meal(String name) => Meal(
        date: start,
        name: name,
        category: '',
        price: 0,
        notes: [],
        mealTypes: [],
      );
      await database.transaction(
        (tx) => tx.insert(
          CanteenMealEntity.tableName(),
          CanteenMealEntity.fromModel(meal('legacy')).toMap(),
        ),
      );
      Future<List<Meal>> visibleMeals() async => repository.queryMealsBetween(
        start,
        end,
        revision: (await repository.readLocation())!.revision,
      );
      final original = await repository.initializeLocation(first, first);
      expect((await visibleMeals()).single.name, 'legacy');

      await repository.selectLocation(second);
      expect(await visibleMeals(), isEmpty);
      await repository.selectLocation(first);
      await expectLater(
        backgroundRepository.replaceWeek(start, end, original.revision, [
          meal('obsolete'),
        ]),
        throwsA(isA<OperationCancelledException>()),
      );
      expect(await visibleMeals(), isEmpty);

      final current = (await repository.readLocation())!;
      await repository.replaceWeek(start, end, current.revision, [
        meal('current'),
      ]);
      expect((await visibleMeals()).single.name, 'current');
    },
  );

  test(
    'confirming Karlsruhe keeps the existing default-location revision',
    () async {
      final repository = CanteenMealRepository(database);
      final original = await repository.initializeLocation(null, null);
      final defaultId = CanteenLocations.defaultLocation.id;

      await repository.selectLocation(defaultId);

      expect(await repository.readLocation(), (
        configuredId: defaultId,
        revision: original.revision,
      ));
      await repository.replaceWeek(
        DateTime(2026, 11, 23),
        DateTime(2026, 11, 28),
        original.revision,
        [],
      );
    },
  );

  test('a legacy cache for another canteen is cleared during import', () async {
    final repository = CanteenMealRepository(database);
    await db.insert('canteen_meals', {'date': 1, 'name': 'old location'});
    final location = await repository.initializeLocation(
      'mannheim_mensaria_metropol',
      CanteenLocations.defaultLocation.id,
    );
    expect(location.configuredId, 'mannheim_mensaria_metropol');
    expect(await db.query('canteen_meals'), isEmpty);
  });
}
