import 'dart:async';

import 'package:sqflite/sqflite.dart';
import 'package:dualmate/schedule/data/schedule_query_information_entity.dart';
import 'package:dualmate/schedule/model/schedule_query_information.dart';
import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/schedule/business/schedule_rename_reconciler.dart';
import 'package:dualmate/schedule/business/schedule_source_identity.dart';
import 'package:dualmate/schedule/model/pending_timetable_rename.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/data/schedule_entry_entity.dart';
import 'package:dualmate/schedule/reminders/canonical_class_name.dart';
import 'package:dualmate/schedule/reminders/class_reminder.dart';

class PreviousScheduleWindow {
  final Schedule schedule;
  final List<ScheduleQueryInformation> coverage;
  final List<TimetableConfiguration> previousSources;
  final List<TimetableConfiguration> currentSources;
  final ScheduleRenameReconciliationResult reconciliation;
  final bool pendingRenamesChanged;

  const PreviousScheduleWindow({
    required this.schedule,
    required this.coverage,
    this.previousSources = const [],
    this.currentSources = const [],
    this.reconciliation = const ScheduleRenameReconciliationResult(),
    this.pendingRenamesChanged = false,
  });
}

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
      final previousSchedule = Schedule.fromList(
        previous.map(ScheduleEntryEntity.decode).toList(),
      );
      final previousSources = await _loadSourcesTx(tx);
      final renameRows = await tx.query(
        'PendingTimetableRenames',
        columns: ['status', 'sourceIdentity', 'oldTitle', 'newTitle'],
      );
      var hasPending = false;
      final dismissedKeys = <TimetableRenameKey>{};
      for (final row in renameRows) {
        if (row['status'] == PendingTimetableRename.statusDismissed) {
          dismissedKeys.add((
            row['sourceIdentity'] as String,
            row['oldTitle'] as String,
            row['newTitle'] as String,
          ));
        } else {
          hasPending = true;
        }
      }
      final shouldReconcile =
          previousSchedule.entries.isNotEmpty &&
          schedule.entries.isNotEmpty &&
          previousSources.any((s) => s.exceptions.isNotEmpty);
      final reconciliation = shouldReconcile
          ? ScheduleRenameReconciler().reconcile(
              sources: previousSources,
              previous: previousSchedule,
              updated: schedule,
              dismissedKeys: dismissedKeys,
            )
          : const ScheduleRenameReconciliationResult();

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

      for (final rename in reconciliation.autoApplied) {
        await _applySelectionRenameTx(
          tx,
          sourceIdentity: rename.sourceIdentity,
          oldTitle: rename.oldTitle,
          newTitle: rename.newTitle,
          selected: rename.included ? 1 : 0,
        );
      }

      for (final pending in reconciliation.uncertain) {
        await tx.insert(
          'PendingTimetableRenames',
          pending.toRow(status: PendingTimetableRename.statusPending),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      final prunedCount = hasPending || reconciliation.uncertain.isNotEmpty
          ? await _prunePendingRenamesTx(tx)
          : 0;
      final currentSources = reconciliation.autoApplied.isEmpty
          ? previousSources
          : await _loadSourcesTx(tx);

      return (
        schedule: previousSchedule,
        coverage: coverage.map(ScheduleQueryInformationEntity.decode).toList(),
        previousSources: previousSources,
        currentSources: currentSources,
        reconciliation: reconciliation,
        pendingRenamesChanged: !reconciliation.isEmpty || prunedCount > 0,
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
    return PreviousScheduleWindow(
      schedule: result.schedule,
      coverage: result.coverage,
      previousSources: result.previousSources,
      currentSources: result.currentSources,
      reconciliation: result.reconciliation,
      pendingRenamesChanged: result.pendingRenamesChanged,
    );
  }

  Future<int> clearSchedule() async {
    await _ensureMigrated();
    return database.transaction((tx) async {
      await tx.delete(ScheduleEntryEntity.tableName());
      await tx.delete(ScheduleQueryInformationEntity.tableName());
      await tx.delete(
        'PendingTimetableRenames',
        where: 'status=?',
        whereArgs: [PendingTimetableRename.statusPending],
      );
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
      final sources = await _loadSourcesTx(tx);
      final state = await tx.query('TimetableConfigurationState');
      return TimetableSnapshot(sources, state.single['revision'] as int);
    });
  }

  Future<List<TimetableConfiguration>> _loadSourcesTx(
    DatabaseExecutor tx,
  ) async {
    final rows = await tx.query('TimetableSources', orderBy: 'position');
    final selections = await tx.query('TimetableModuleSelections');
    return rows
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
      await tx.rawDelete(
        "DELETE FROM PendingTimetableRenames WHERE sourceIdentity NOT IN (SELECT id FROM TimetableSources)",
      );
      for (final entry in seedEntries) {
        if (ids.contains(entry.sourceIdentity)) await _seedEntry(tx, entry);
      }
      await _prunePendingRenamesTx(tx);
      if (changedSources) await tx.delete('ScheduleQueryInformation');
      await tx.rawInsert(
        'INSERT OR IGNORE INTO TimetableConfigurationState(id) VALUES(1)',
      );
      await _incrementRevision(tx);
    });
  }

  Future<List<PendingTimetableRename>> loadPendingRenames() async {
    await _ensureMigrated();
    final existing = await database.queryRows(
      'PendingTimetableRenames',
      where: 'status=?',
      whereArgs: [PendingTimetableRename.statusPending],
      orderBy: 'candidateStart ASC, createdAt ASC',
    );
    if (existing.isEmpty) return const [];
    return database.transaction((tx) async {
      await _prunePendingRenamesTx(tx);
      final rows = await tx.query(
        'PendingTimetableRenames',
        where: 'status=?',
        whereArgs: [PendingTimetableRename.statusPending],
        orderBy: 'candidateStart ASC, createdAt ASC',
      );
      return rows.map(PendingTimetableRename.fromRow).toList();
    });
  }

  Future<void> acceptPendingRename(PendingTimetableRename rename) async {
    await _ensureMigrated();
    await database.transaction((tx) async {
      const pendingWhere =
          'sourceIdentity=? AND oldTitle=? AND newTitle=? AND status=?';
      final pendingArgs = [
        rename.sourceIdentity,
        rename.oldTitle,
        rename.newTitle,
        PendingTimetableRename.statusPending,
      ];
      final pendingExists = (await tx.query(
        'PendingTimetableRenames',
        columns: ['status'],
        where: pendingWhere,
        whereArgs: pendingArgs,
        limit: 1,
      )).isNotEmpty;
      final candidateExists = pendingExists &&
          (await tx.query(
            ScheduleEntryEntity.tableName(),
            columns: ['id'],
            where: 'sourceIdentity=? AND title=?',
            whereArgs: [rename.sourceIdentity, rename.newTitle],
            limit: 1,
          )).isNotEmpty;
      if (candidateExists &&
          await _isWhitelistSourceTx(tx, rename.sourceIdentity)) {
        await _applySelectionRenameTx(
          tx,
          sourceIdentity: rename.sourceIdentity,
          oldTitle: rename.oldTitle,
          newTitle: rename.newTitle,
          selected: 1,
        );
      } else if (pendingExists) {
        await tx.delete(
          'PendingTimetableRenames',
          where: pendingWhere,
          whereArgs: pendingArgs,
        );
      }
      await _incrementRevision(tx);
    });
  }

  Future<void> dismissPendingRename(PendingTimetableRename rename) async {
    await _ensureMigrated();
    await database.insertOrReplace(
      'PendingTimetableRenames',
      rename.toRow(status: PendingTimetableRename.statusDismissed),
    );
  }

  Future<void> revertAutoKeptRenames(
    List<AutoAppliedTimetableRename> renames,
  ) async {
    if (renames.isEmpty) return;
    await _ensureMigrated();
    final now = DateTime.now();
    await database.transaction((tx) async {
      for (final rename in renames) {
        if (!rename.included ||
            !await _isWhitelistSourceTx(tx, rename.sourceIdentity)) {
          continue;
        }
        await tx.delete(
          'TimetableModuleSelections',
          where: 'sourceIdentity=? AND title=?',
          whereArgs: [rename.sourceIdentity, rename.newTitle],
        );
        await tx.insert('TimetableModuleSelections', {
          'sourceIdentity': rename.sourceIdentity,
          'title': rename.oldTitle,
          'selected': 1,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await _migrateReminderRulesTx(
          tx,
          sourceIdentity: rename.sourceIdentity,
          oldTitle: rename.newTitle,
          newTitle: rename.oldTitle,
          removeOldRule: true,
        );
        await tx.insert(
          'PendingTimetableRenames',
          PendingTimetableRename(
            sourceIdentity: rename.sourceIdentity,
            oldTitle: rename.oldTitle,
            newTitle: rename.newTitle,
            candidateStart: now,
            candidateEnd: now,
            createdAt: now,
          ).toRow(status: PendingTimetableRename.statusDismissed),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await _incrementRevision(tx);
    });
  }

  Future<bool> _isWhitelistSourceTx(DatabaseExecutor tx, String id) async =>
      (await tx.query(
        'TimetableSources',
        columns: ['includeAll'],
        where: 'id=?',
        whereArgs: [id],
        limit: 1,
      )).firstOrNull?['includeAll'] == 0;

  Future<void> _applySelectionRenameTx(
    DatabaseExecutor tx, {
    required String sourceIdentity,
    required String oldTitle,
    required String newTitle,
    required int selected,
  }) async {
    await tx.insert('TimetableModuleSelections', {
      'sourceIdentity': sourceIdentity,
      'title': newTitle,
      'selected': selected,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    final hasOldEntries = (await tx.query(
      ScheduleEntryEntity.tableName(),
      columns: ['id'],
      where: 'sourceIdentity=? AND title=?',
      whereArgs: [sourceIdentity, oldTitle],
      limit: 1,
    )).isNotEmpty;
    if (!hasOldEntries) {
      await tx.delete(
        'TimetableModuleSelections',
        where: 'sourceIdentity=? AND title=?',
        whereArgs: [sourceIdentity, oldTitle],
      );
    }
    if (selected == 1) {
      final oldCanonical = CanonicalClassName.fromTitle(oldTitle);
      final keepOldRule = hasOldEntries ||
          (await tx.query(
            'TimetableModuleSelections',
            columns: ['title'],
            where: 'sourceIdentity=? AND selected=1 AND title!=?',
            whereArgs: [sourceIdentity, newTitle],
          )).any(
            (r) => CanonicalClassName.fromTitle(r['title'] as String) == oldCanonical,
          );
      await _migrateReminderRulesTx(
        tx,
        sourceIdentity: sourceIdentity,
        oldTitle: oldTitle,
        newTitle: newTitle,
        removeOldRule: !keepOldRule,
      );
    }
    await tx.delete(
      'PendingTimetableRenames',
      where: 'sourceIdentity=? AND status=? AND (oldTitle=? OR newTitle=?)',
      whereArgs: [
        sourceIdentity,
        PendingTimetableRename.statusPending,
        oldTitle,
        newTitle,
      ],
    );
  }

  Future<void> _migrateReminderRulesTx(
    DatabaseExecutor tx, {
    required String sourceIdentity,
    required String oldTitle,
    required String newTitle,
    required bool removeOldRule,
  }) async {
    final oldCanonical = CanonicalClassName.fromTitle(oldTitle);
    final newCanonical = CanonicalClassName.fromTitle(newTitle);
    if (oldCanonical == newCanonical) return;
    final rows = await tx.query(
      'ClassReminderRules',
      where: 'sourceIdentity=? AND canonicalTitle=?',
      whereArgs: [sourceIdentity, oldCanonical],
    );
    for (final row in rows) {
      final scope = ClassReminderScope.values[row['scope'] as int];
      final occurrenceStartMs = row['occurrenceStart'] as int?;
      if (scope == ClassReminderScope.oneTime && !removeOldRule) {
        final stillUsesOld = occurrenceStartMs != null &&
            (await tx.query(
              ScheduleEntryEntity.tableName(),
              columns: ['title'],
              where: 'sourceIdentity=? AND start=?',
              whereArgs: [sourceIdentity, occurrenceStartMs],
            )).any(
              (e) => CanonicalClassName.fromTitle(e['title'] as String) == oldCanonical,
            );
        if (stillUsesOld) continue;
      }
      final newId = ClassReminderIdentity.ruleId(
        scope: scope,
        canonicalTitle: newCanonical,
        sourceIdentity: sourceIdentity,
        occurrenceStart: occurrenceStartMs == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(occurrenceStartMs),
      );
      await tx.insert('ClassReminderRules', {
        ...row,
        'id': newId,
        'canonicalTitle': newCanonical,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      if (removeOldRule || scope == ClassReminderScope.oneTime) {
        await tx.delete(
          'ClassReminderRules',
          where: 'id=?',
          whereArgs: [row['id']],
        );
      }
    }
  }

  Future<int> _prunePendingRenamesTx(DatabaseExecutor tx) => tx.rawDelete(
    '''DELETE FROM PendingTimetableRenames
       WHERE status = ?
         AND (
           sourceIdentity NOT IN (SELECT id FROM TimetableSources WHERE includeAll = 0)
           OR EXISTS (
             SELECT 1 FROM TimetableModuleSelections s
             WHERE s.sourceIdentity = PendingTimetableRenames.sourceIdentity
               AND s.title = PendingTimetableRenames.newTitle AND s.selected = 1
           )
           OR NOT EXISTS (
             SELECT 1 FROM ScheduleEntries e
             WHERE e.sourceIdentity = PendingTimetableRenames.sourceIdentity
               AND e.title = PendingTimetableRenames.newTitle
           )
           OR NOT EXISTS (
             SELECT 1 FROM TimetableModuleSelections s
             WHERE s.sourceIdentity = PendingTimetableRenames.sourceIdentity
               AND s.title = PendingTimetableRenames.oldTitle AND s.selected = 1
           )
         )''',
    [PendingTimetableRename.statusPending],
  );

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
