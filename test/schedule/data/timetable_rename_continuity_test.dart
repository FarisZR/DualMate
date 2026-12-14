import 'dart:convert';
import 'dart:io';

import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/data/preferences/preferences_access.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/data/preferences/secure_storage_access.dart';
import 'package:dualmate/common/data/sql_scripts.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/business/schedule_diff_calculator.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/data/schedule_entry_repository.dart';
import 'package:dualmate/schedule/data/schedule_query_information_repository.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';
import 'package:dualmate/schedule/model/pending_timetable_rename.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/schedule/reminders/canonical_class_name.dart';
import 'package:dualmate/schedule/reminders/class_reminder.dart';
import 'package:dualmate/schedule/reminders/class_reminder_coordinator.dart';
import 'package:dualmate/schedule/reminders/class_reminder_repository.dart';
import 'package:dualmate/schedule/reminders/class_reminder_scheduler.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Database db;
  late DatabaseAccess access;
  late PreferencesProvider preferences;
  late TimetableRepository repository;
  late ScheduleSourceProvider sources;
  late ScheduleProvider provider;
  late _ScriptedSource remote;

  const primaryId = 'rapla:b4';
  const secondaryId = 'rapla:b6';
  final weekStart = DateTime(2026, 12, 7);
  final weekEnd = DateTime(2026, 12, 14);
  final slotStart = DateTime(2026, 12, 8, 9);

  ScheduleEntry entry(
    String title, {
    DateTime? start,
    ScheduleEntryType type = ScheduleEntryType.Exam,
    String room = 'E001',
  }) {
    final s = start ?? slotStart;
    return ScheduleEntry(
      sourceIdentity: secondaryId,
      title: title,
      start: s,
      end: s.add(const Duration(hours: 2)),
      details: '',
      professor: '',
      room: room,
      type: type,
    );
  }

  ClassReminderRule rule(
    String title, {
    required ClassReminderScope scope,
    DateTime? occurrenceStart,
    int offsetMinutes = 15,
  }) {
    final canonical = CanonicalClassName.fromTitle(title);
    return ClassReminderRule(
      id: ClassReminderIdentity.ruleId(
        scope: scope,
        canonicalTitle: canonical,
        sourceIdentity: secondaryId,
        occurrenceStart: occurrenceStart,
      ),
      scope: scope,
      canonicalTitle: canonical,
      offset: Duration(minutes: offsetMinutes),
      sourceIdentity: secondaryId,
      occurrenceStart: occurrenceStart,
      occurrenceEnd: occurrenceStart?.add(const Duration(hours: 2)),
    );
  }

  Future<ScheduleQueryResult> sync(List<ScheduleEntry> next) {
    remote.entries = next;
    return provider.getUpdatedSchedule(weekStart, weekEnd, CancellationToken());
  }

  String readNativeWidgetSql() {
    final kotlin = File(
      'android/app/src/main/kotlin/com/fariszr/dualmate/database/ScheduleProvider.kt',
    ).readAsStringSync();
    final constant = kotlin
        .split('private const val SCHEDULE_ENTRIES_BETWEEN_SQL =')
        .last;
    return RegExp(r'"(?:[^"\\]|\\.)*"')
        .allMatches(constant)
        .map((m) => jsonDecode(m.group(0)!) as String)
        .join();
  }

  setUp(() async {
    sqfliteFfiInit();
    db = await DatabaseAccess.open(
      inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    addTearDown(db.close);
    access = DatabaseAccess(database: db);
    SharedPreferences.setMockInitialValues({
      PreferencesProvider.PrettifySchedule: false,
    });
    preferences = PreferencesProvider(
      PreferencesAccess(),
      SecureStorageAccess(),
    );
    repository = TimetableRepository(access, preferences);
    await repository.save([
      TimetableConfiguration(
        id: primaryId,
        label: 'B4',
        type: ScheduleSourceType.Ical,
        value: 'https://ical.example/b4.ics',
        includeAll: true,
      ),
      TimetableConfiguration(
        id: secondaryId,
        label: 'B6',
        type: ScheduleSourceType.Ical,
        value: 'https://ical.example/b6.ics',
        includeAll: false,
        exceptions: {'Klausur Netztechnik  KA-TINF25B6'},
      ),
    ]);
    sources = ScheduleSourceProvider(preferences, true, repository);
    await sources.setupScheduleSource();
    remote = _ScriptedSource();
    sources.usePerformanceFixtureSource(remote);
    provider = ScheduleProvider(
      sources,
      ScheduleEntryRepository(access),
      ScheduleQueryInformationRepository(access),
      preferences,
      repository,
    );
  });

  test(
    'version 9 upgrade adds externalId and PendingTimetableRenames cleanly',
    () async {
      final dir = await Directory.systemTemp.createTemp('dualmate-v9-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/Database.db';
      final v9 = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 9,
          onCreate: (database, version) async {
            for (final migration in SqlScripts.databaseMigrationScripts.take(
              version,
            )) {
              for (final statement in migration) {
                await database.execute(statement);
              }
            }
          },
        ),
      );
      await v9.insert('TimetableConfigurationState', {'id': 1, 'revision': 1});
      await v9.insert('TimetableSources', {
        'id': secondaryId,
        'label': 'B6',
        'type': ScheduleSourceType.Rapla.index,
        'value': 'https://rapla.example/b6',
        'includeAll': 0,
        'position': 0,
      });
      await v9.insert('ScheduleEntries', {
        'sourceIdentity': secondaryId,
        'start': 1000,
        'end': 2000,
        'title': 'Klausur Netztechnik',
        'type': ScheduleEntryType.Exam.index,
      });
      await v9.close();

      final upgraded = await DatabaseAccess.open(
        path,
        factory: databaseFactoryFfi,
      );
      addTearDown(upgraded.close);

      expect(
        await upgraded.getVersion(),
        SqlScripts.databaseMigrationScripts.length,
      );
      final row = (await upgraded.query('ScheduleEntries')).single;
      expect(row['title'], 'Klausur Netztechnik');
      expect(row.containsKey('externalId'), isTrue);
      expect(await upgraded.query('PendingTimetableRenames'), isEmpty);
    },
  );

  test('high-confidence rename auto-keeps selection, updates widget SQL, avoids false removal diff, and supports Undo', () async {
    final diffs = <ScheduleDiff>[];
    final autoKeptEvents = <List<AutoAppliedTimetableRename>>[];
    provider.addScheduleEntryChangedCallback(
      (diff, _) async => diffs.add(diff),
    );
    provider.addRenamesCallback((kept) {
      if (kept.isNotEmpty) autoKeptEvents.add(kept);
    });

    final first = await sync([entry('Klausur Netztechnik  KA-TINF25B6')]);
    expect(first.schedule.entries.map((e) => e.title), [
      'Klausur Netztechnik  KA-TINF25B6',
    ]);
    diffs.clear();
    autoKeptEvents.clear();

    final second = await sync([entry('Klausur Netztechnik')]);
    expect(second.schedule.entries.map((e) => e.title), [
      'Klausur Netztechnik',
    ]);
    expect(autoKeptEvents.single.single.newTitle, 'Klausur Netztechnik');
    expect(diffs.single.removedEntries, isEmpty);
    expect(diffs.single.addedEntries, isEmpty);
    expect(diffs.single.updatedEntries.single.properties, ['title']);

    final nativeRows = await db.rawQuery(readNativeWidgetSql(), [
      weekStart.millisecondsSinceEpoch,
      weekEnd.millisecondsSinceEpoch,
    ]);
    expect(nativeRows.map((r) => r['title']), ['Klausur Netztechnik']);
    expect((await repository.load())[1].exceptions, {'Klausur Netztechnik'});

    await provider.revertAutoKeptRenames(autoKeptEvents.single);
    expect(
      (await provider.getCachedSchedule(weekStart, weekEnd)).entries,
      isEmpty,
    );

    // Replaying the old title and renaming it again stays suppressed.
    autoKeptEvents.clear();
    await sync([entry('Klausur Netztechnik  KA-TINF25B6')]);
    await sync([entry('Klausur Netztechnik')]);
    expect(autoKeptEvents, isEmpty);
    expect(
      (await provider.getCachedSchedule(weekStart, weekEnd)).entries,
      isEmpty,
    );
  });

  test(
    'uncertain rename persists across restart and resolves on Show or Ignore',
    () async {
      await sync([entry('Klausur Netztechnik  KA-TINF25B6')]);
      await sync([entry('Prüfung NT')]);

      final pending = await TimetableRepository(
        access,
        preferences,
      ).loadPendingRenames();
      expect(pending.single.oldTitle, 'Klausur Netztechnik  KA-TINF25B6');
      expect(pending.single.newTitle, 'Prüfung NT');

      await provider.acceptPendingRename(pending.single);
      expect(await repository.loadPendingRenames(), isEmpty);
      expect(
        (await provider.getCachedSchedule(
          weekStart,
          weekEnd,
        )).entries.map((e) => e.title),
        ['Prüfung NT'],
      );
      final nativeRows = await db.rawQuery(readNativeWidgetSql(), [
        weekStart.millisecondsSinceEpoch,
        weekEnd.millisecondsSinceEpoch,
      ]);
      expect(nativeRows.map((r) => r['title']), ['Prüfung NT']);
    },
  );

  test('ignoring an uncertain rename suppresses future re-prompts', () async {
    await sync([entry('Klausur Netztechnik  KA-TINF25B6')]);
    await sync([entry('Prüfung NT')]);
    final pending = await provider.loadPendingRenames();
    expect(pending, hasLength(1));

    await provider.dismissPendingRename(pending.single);
    expect(await provider.loadPendingRenames(), isEmpty);

    await sync([entry('Klausur Netztechnik  KA-TINF25B6')]);
    await sync([entry('Prüfung NT')]);
    expect(await provider.loadPendingRenames(), isEmpty);
  });

  test('reminders survive auto-rename migration and pending uncertain rename without deletion', () async {
    final now = DateTime(2026, 12, 7, 8);
    final reminders = ClassReminderRepository(access);
    await reminders.saveRule(
      rule(
        'Klausur Netztechnik  KA-TINF25B6',
        scope: ClassReminderScope.recurring,
      ),
    );
    await sync([entry('Klausur Netztechnik  KA-TINF25B6')]);
    await sync([entry('Klausur Netztechnik')]);
    expect(
      (await reminders.loadRelevantRules(
        sourceIdentity: secondaryId,
        now: now,
      )).map((r) => r.canonicalTitle),
      ['Klausur Netztechnik'],
    );

    await reminders.saveRule(
      rule(
        'Klausur Netztechnik',
        scope: ClassReminderScope.oneTime,
        occurrenceStart: slotStart,
        offsetMinutes: 30,
      ),
    );
    await sync([entry('Prüfung NT')]);
    final pending = await provider.loadPendingRenames();
    expect(pending, hasLength(1));

    final coordinator = ClassReminderCoordinator(
      repository: reminders,
      scheduler: _NoopScheduler(),
      now: () => now,
    );
    await coordinator.reconcile(
      schedule: Schedule.fromList([
        entry(
          'Other Visible Class',
          type: ScheduleEntryType.Class,
          room: 'B101',
        ),
      ]),
      start: weekStart,
      end: weekEnd,
      sourceIdentity: secondaryId,
      protectedCanonicalTitles: {
        CanonicalClassName.fromTitle(pending.single.oldTitle),
      },
    );
    final oneTime = (await reminders.loadRelevantRules(
      sourceIdentity: secondaryId,
      now: now,
    )).where((r) => r.scope == ClassReminderScope.oneTime).toList();
    expect(oneTime.single.canonicalTitle, 'Klausur Netztechnik');

    await provider.dismissPendingRename(pending.single);
    await provider.acceptPendingRename(pending.single);
    expect((await repository.load())[1].exceptions, {'Klausur Netztechnik'});

    await db.insert(
      'PendingTimetableRenames',
      pending.single.toRow(status: PendingTimetableRename.statusPending),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    var notified = 0;
    provider.addRenamesCallback((_) => notified++);
    await sync(const []);
    expect(notified, 1);
    expect(await provider.loadPendingRenames(), isEmpty);
  });

  test('partial rename does not duplicate one-time reminders and Undo restores them', () async {
    final monStart = DateTime(2026, 12, 7, 9);
    final wedStart = DateTime(2026, 12, 9, 9);
    final now = DateTime(2026, 12, 6, 8);
    final reminders = ClassReminderRepository(access);
    final oldCanonical = CanonicalClassName.fromTitle(
      'Klausur Netztechnik  KA-TINF25B6',
    );
    await reminders.saveRule(
      rule(
        'Klausur Netztechnik  KA-TINF25B6',
        scope: ClassReminderScope.oneTime,
        occurrenceStart: wedStart,
      ),
    );
    await sync([
      entry('Klausur Netztechnik  KA-TINF25B6', start: monStart),
      entry('Klausur Netztechnik  KA-TINF25B6', start: wedStart),
    ]);

    final autoKept = <AutoAppliedTimetableRename>[];
    provider.addRenamesCallback(autoKept.addAll);
    await sync([
      entry('Klausur Netztechnik', start: monStart),
      entry('Klausur Netztechnik  KA-TINF25B6', start: wedStart),
    ]);
    expect(
      (await reminders.loadRelevantRules(
        sourceIdentity: secondaryId,
        now: now,
      )).single.canonicalTitle,
      oldCanonical,
    );

    final secondAutoKept = <AutoAppliedTimetableRename>[];
    provider.addRenamesCallback(secondAutoKept.addAll);
    await sync([
      entry('Klausur Netztechnik', start: monStart),
      entry('Klausur Netztechnik', start: wedStart),
    ]);
    expect(secondAutoKept, isEmpty);
    expect((await repository.load())[1].exceptions, {'Klausur Netztechnik'});
    expect(
      (await reminders.loadRelevantRules(
        sourceIdentity: secondaryId,
        now: now,
      )).single.canonicalTitle,
      'Klausur Netztechnik',
    );

    await provider.revertAutoKeptRenames(autoKept);
    expect(
      (await reminders.loadRelevantRules(
        sourceIdentity: secondaryId,
        now: now,
      )).single.canonicalTitle,
      oldCanonical,
    );
  });
}

class _NoopScheduler implements ClassReminderScheduler {
  @override
  Future<void> cancel(int notificationId) async {}
  @override
  Future<void> schedule(ClassReminderNotificationRequest request) async {}
}

class _ScriptedSource implements ScheduleSource {
  List<ScheduleEntry> entries = const [];
  @override
  bool canQuery() => true;
  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? token,
  ]) async => ScheduleQueryResult(Schedule.fromList(entries), const []);
}
