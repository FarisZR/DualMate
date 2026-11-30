import 'dart:async';

import 'package:sqflite/sqflite.dart';
import 'package:dualmate/schedule/data/schedule_query_information_entity.dart';
import 'package:dualmate/schedule/model/schedule_query_information.dart';
import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_identity.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/data/schedule_entry_entity.dart';

typedef PreviousScheduleWindow = ({
  Schedule schedule,
  List<ScheduleQueryInformation> coverage,
});

class TimetableSnapshot {
  final List<TimetableConfiguration> sources;
  final int revision;
  TimetableSnapshot(this.sources, this.revision);
}

class TimetableRepository {
  final DatabaseAccess database;
  final PreferencesProvider preferences;
  TimetableRepository(this.database, this.preferences);

  /// The persisted revision also covers refreshes running in another isolate.
  Future<PreviousScheduleWindow> persistSchedule(
    Schedule schedule,
    DateTime start,
    DateTime end,
    int revision,
  ) async {
    final result = await database.transaction((tx) async {
      final state = await tx.query('TimetableConfigurationState');
      if (state.single['revision'] != revision) {
        throw OperationCancelledException();
      }

      final entriesTable = ScheduleEntryEntity.tableName();
      final coverageTable = ScheduleQueryInformationEntity.tableName();
      final bounds = [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch];
      final previous = await tx.query(
        entriesTable,
        where: ScheduleEntryEntity.overlappingWindow,
        whereArgs: bounds,
      );
      final coverage = await tx.query(
        coverageTable,
        where: ScheduleQueryInformationEntity.coversWindow,
        whereArgs: bounds,
      );

      final batch = tx.batch();
      batch.delete(
        entriesTable,
        where: ScheduleEntryEntity.overlappingWindow,
        whereArgs: bounds,
      );
      for (final entry in schedule.entries) {
        batch.insert(
          entriesTable,
          ScheduleEntryEntity.fromModel(entry).toMap()..remove('id'),
        );
      }
      batch.insert(
        coverageTable,
        ScheduleQueryInformationEntity.fromModel(
          ScheduleQueryInformation(start, end, DateTime.now()),
        ).toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      final changes = await batch.commit();
      return (
        schedule: Schedule.fromList(
          previous.map(ScheduleEntryEntity.decode).toList(),
        ),
        coverage: coverage.map(ScheduleQueryInformationEntity.decode).toList(),
        insertedIds: changes
            .skip(1)
            .take(schedule.entries.length)
            .cast<int>()
            .toList(),
      );
    });
    for (var index = 0; index < schedule.entries.length; index++) {
      schedule.entries[index].id = result.insertedIds[index];
    }
    return (schedule: result.schedule, coverage: result.coverage);
  }

  Future<int> clearSchedule() async {
    await _ensureMigrated();
    return database.transaction((tx) async {
      await tx.delete(ScheduleEntryEntity.tableName());
      await tx.delete(ScheduleQueryInformationEntity.tableName());
      await _incrementRevision(tx);
      return (await tx.query('TimetableConfigurationState')).single['revision']
          as int;
    });
  }

  Future<List<TimetableConfiguration>> load() async =>
      (await loadSnapshot()).sources;

  Future<TimetableSnapshot> loadSnapshot() async {
    await _ensureMigrated();
    return database.transaction((tx) async {
      final rows = await tx.query('TimetableSources', orderBy: 'position');
      final selections = await tx.query('TimetableModuleSelections');
      final state = await tx.query('TimetableConfigurationState');
      final sources = rows
          .map(
            (row) => TimetableConfiguration(
              id: row['id'] as String,
              label: row['label'] as String,
              type: ScheduleSourceType.values[row['type'] as int],
              value: row['value'] as String,
              includeAll: row['includeAll'] == 1,
              exceptions: selections
                  .where((s) => s['sourceIdentity'] == row['id'])
                  .map((s) => s['title'] as String)
                  .toSet(),
            ),
          )
          .toList();
      return TimetableSnapshot(sources, state.single['revision'] as int);
    });
  }

  Future<void> _ensureMigrated() async {
    if ((await database.queryRows('TimetableConfigurationState')).isEmpty) {
      await _migrateLegacy();
    }
  }

  Future<void> _migrateLegacy() async {
    final type =
        ScheduleSourceType.values[await preferences.getScheduleSourceType()];
    final value = switch (type) {
      ScheduleSourceType.Rapla => await preferences.getRaplaUrl(),
      ScheduleSourceType.Ical => await preferences.getIcalUrl(),
      ScheduleSourceType.Dualis =>
        (await preferences.loadDualisCredentials()).username,
      ScheduleSourceType.None => '',
    };
    final hidden = await database.queryRows('ScheduleEntryFilters');
    final primary = type == ScheduleSourceType.None
        ? null
        : TimetableConfiguration(
            id: ScheduleSourceIdentity.create(type, value),
            label: labelFor(type, value),
            type: type,
            value: value,
            includeAll: true,
            exceptions: hidden.map((r) => r['title'] as String).toSet(),
          );
    await database.transaction((tx) async {
      // The marker and migration are committed together, also in background isolates.
      if ((await tx.query('TimetableConfigurationState')).isNotEmpty) return;
      if (primary != null) {
        await tx.insert('TimetableSources', primary.toRow(0));
        for (final title in primary.exceptions) {
          await tx.insert('TimetableModuleSelections', {
            'sourceIdentity': primary.id,
            'title': title,
            'selected': 0,
          });
        }
        await tx.rawUpdate(
          "UPDATE ScheduleEntries SET sourceIdentity=? WHERE sourceIdentity=''",
          [primary.id],
        );
      }
      await tx.insert('TimetableConfigurationState', {'id': 1});
    });
  }

  Future<void> save(
    List<TimetableConfiguration> sources, {
    List<ScheduleEntry> seedEntries = const [],
  }) async {
    if (sources.map((s) => s.id).toSet().length != sources.length) {
      throw ArgumentError('Duplicate timetable');
    }
    await database.transaction((tx) async {
      final previous = await tx.query('TimetableSources', columns: ['id']);
      final ids = sources.map((s) => s.id).toSet();
      final changedSources =
          previous.length != ids.length ||
          previous.any((row) => !ids.contains(row['id']));
      await tx.delete('TimetableModuleSelections');
      await tx.delete('TimetableSources');
      for (var i = 0; i < sources.length; i++) {
        final source = sources[i];
        await tx.insert('TimetableSources', source.toRow(i));
        for (final title in source.exceptions) {
          await tx.insert('TimetableModuleSelections', {
            'sourceIdentity': source.id,
            'title': title,
            'selected': source.includeAll ? 0 : 1,
          });
        }
      }
      await tx.rawDelete(
        "DELETE FROM ScheduleEntries WHERE sourceIdentity NOT IN (SELECT id FROM TimetableSources)",
      );
      for (final entry in seedEntries) {
        if (ids.contains(entry.sourceIdentity)) await _seedEntry(tx, entry);
      }
      if (changedSources) await tx.delete('ScheduleQueryInformation');
      await tx.rawInsert(
        'INSERT OR IGNORE INTO TimetableConfigurationState(id) VALUES(1)',
      );
      await _incrementRevision(tx);
    });
  }

  Future<void> _seedEntry(DatabaseExecutor tx, ScheduleEntry entry) async {
    final table = ScheduleEntryEntity.tableName();
    final row = ScheduleEntryEntity.fromModel(entry).toMap()..remove('id');
    final existing = await tx.query(
      table,
      columns: ['id'],
      where: ScheduleEntryEntity.matchingOccurrence,
      whereArgs: ScheduleEntryEntity.occurrenceBindings(entry),
      limit: 1,
    );
    if (existing.isEmpty) {
      await tx.insert(table, row);
    } else {
      await tx.update(
        table,
        row,
        where: 'id=?',
        whereArgs: [existing.single['id']],
      );
    }
  }

  Future<void> _incrementRevision(DatabaseExecutor tx) async {
    await tx.rawUpdate(
      'UPDATE TimetableConfigurationState SET revision=revision+1 WHERE id=1',
    );
  }

  Future<Map<String, List<String>>> moduleNames() async {
    final rows = await database.rawQuery(
      'SELECT DISTINCT sourceIdentity, title FROM ScheduleEntries ORDER BY title COLLATE NOCASE',
      [],
    );
    final result = <String, List<String>>{};
    for (final row in rows) {
      result
          .putIfAbsent(row['sourceIdentity'] as String, () => [])
          .add(row['title'] as String);
    }
    return result;
  }

  static String labelFor(ScheduleSourceType type, String value) {
    final uri = Uri.tryParse(value);
    return uri?.queryParameters['file'] ??
        uri?.queryParameters['name'] ??
        (type == ScheduleSourceType.Dualis ? 'Dualis' : uri?.host ?? type.name);
  }
}
