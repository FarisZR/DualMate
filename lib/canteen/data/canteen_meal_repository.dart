import 'package:dualmate/canteen/data/canteen_meal_entity.dart';
import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:sqflite/sqflite.dart';

typedef CanteenCacheSelection = ({String? configuredId, int revision});

class CanteenMealRepository {
  final DatabaseAccess _database;

  CanteenMealRepository(this._database);

  static const _stateTable = 'CanteenCacheState';
  static const _weekPredicate = 'date>=? AND date<?';
  static const _revisionPredicate =
      '$_weekPredicate AND EXISTS (SELECT 1 FROM $_stateTable WHERE revision=?)';

  Future<CanteenCacheSelection?> readLocation() async {
    final rows = await _database.queryRows(_stateTable);
    return rows.isEmpty ? null : _selectionFromRow(rows.single);
  }

  Future<CanteenCacheSelection> initializeLocation(
    String? configuredId,
    String? legacyCacheId,
  ) {
    return _database.transaction((tx) async {
      final rows = await tx.query(_stateTable);
      if (rows.isNotEmpty) return _selectionFromRow(rows.single);
      final defaultId = CanteenLocations.defaultLocation.id;
      if ((configuredId ?? defaultId) != (legacyCacheId ?? defaultId)) {
        await tx.delete(CanteenMealEntity.tableName());
      }
      await tx.insert(_stateTable, {'id': 1, 'locationId': configuredId});
      return (configuredId: configuredId, revision: 0);
    });
  }

  Future<void> selectLocation(String locationId) {
    return _database.transaction((tx) async {
      final current = await _readLocation(tx);
      if (current.configuredId == locationId) return;
      final locationChanged =
          (current.configuredId ?? CanteenLocations.defaultLocation.id) !=
          locationId;
      if (locationChanged) {
        await tx.delete(CanteenMealEntity.tableName());
      }
      await tx.update(_stateTable, {
        'locationId': locationId,
        'revision': locationChanged ? current.revision + 1 : current.revision,
      });
    });
  }

  Future<void> replaceWeek(
    DateTime start,
    DateTime end,
    int revision,
    List<Meal> meals,
  ) {
    final table = CanteenMealEntity.tableName();
    final rows = meals.map((meal) => CanteenMealEntity.fromModel(meal).toMap());
    return _database.transaction((tx) async {
      if ((await _readLocation(tx)).revision != revision) {
        throw OperationCancelledException();
      }
      final batch = tx.batch();
      batch.delete(
        table,
        where: _weekPredicate,
        whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
      );
      for (final row in rows) {
        batch.insert(table, row);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<CanteenCacheSelection> _readLocation(DatabaseExecutor tx) async {
    return _selectionFromRow((await tx.query(_stateTable)).single);
  }

  CanteenCacheSelection _selectionFromRow(Map<String, Object?> row) {
    return (
      configuredId: row['locationId'] as String?,
      revision: row['revision'] as int,
    );
  }

  Future<List<Meal>> queryMealsBetween(
    DateTime start,
    DateTime end, {
    required int revision,
  }) async {
    var rows = await _database.queryRows(
      CanteenMealEntity.tableName(),
      where: _revisionPredicate,
      whereArgs: [
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
        revision,
      ],
      // Rows are written in the canteen's own order, mains before sides.
      orderBy: "date ASC, id ASC",
    );

    var meals = <Meal>[];
    for (var row in rows) {
      meals.add(CanteenMealEntity.fromMap(row).asMeal());
    }

    return meals;
  }

  Future<DateTime?> latestMealDateBetween(
    DateTime start,
    DateTime end, {
    required int revision,
  }) async {
    final rows = await _database.rawQuery(
      "SELECT MAX(date) as last_date FROM ${CanteenMealEntity.tableName()} WHERE $_revisionPredicate",
      [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch, revision],
    );

    if (rows.isEmpty) return null;

    var value = rows.first["last_date"];
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }

    return null;
  }
}
