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

  String readNativeWidgetSql() {
    final kotlin = File(
      'android/app/src/main/kotlin/com/fariszr/dualmate/database/ScheduleProvider.kt',
    ).readAsStringSync();
    final constant = kotlin
        .split('private const val SCHEDULE_ENTRIES_BETWEEN_SQL =')
        .last;
    return RegExp(r'"(?:[^"\\]|\\.)*"')
        .allMatches(constant)
        .map((match) => jsonDecode(match.group(0)!) as String)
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
      final rows = await upgraded.query('ScheduleEntries');
      expect(rows.single['title'], 'Klausur Netztechnik');
      expect(rows.single.containsKey('externalId'), isTrue);
      expect(await upgraded.query('PendingTimetableRenames'), isEmpty);
    },
  );

  test('high-confidence rename auto-keeps selection, updates widget SQL, avoids false removal diff, and supports Undo', () async {
    final start = DateTime(2026, 12, 7);
    final end = DateTime(2026, 12, 14);
    final examStart = DateTime(2026, 12, 8, 9);
    final examEnd = DateTime(2026, 12, 8, 11);

    remote.entries = [
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Klausur Netztechnik  KA-TINF25B6',
        start: examStart,
        end: examEnd,
        details: '',
        professor: '',
        room: 'E001',
        type: ScheduleEntryType.Exam,
      ),
    ];

    final diffs = <ScheduleDiff>[];
    final autoKeptEvents = <List<AutoAppliedTimetableRename>>[];
    provider.addScheduleEntryChangedCallback((diff, _) async {
      diffs.add(diff);
    });
    provider.addAutoKeptRenamesCallback(autoKeptEvents.add);

    // Initial baseline sync.
    final first = await provider.getUpdatedSchedule(
      start,
      end,
      CancellationToken(),
    );
    expect(first.schedule.entries.map((e) => e.title), [
      'Klausur Netztechnik  KA-TINF25B6',
    ]);
    diffs.clear();
    autoKeptEvents.clear();

    // Admin removes the class code from the exam title in Rapla.
    remote.entries = [
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Klausur Netztechnik',
        start: examStart,
        end: examEnd,
        details: '',
        professor: '',
        room: 'E001',
        type: ScheduleEntryType.Exam,
      ),
    ];

    final second = await provider.getUpdatedSchedule(
      start,
      end,
      CancellationToken(),
    );

    // 1. Renamed exam remains visible immediately in Flutter schedule.
    expect(second.schedule.entries.map((e) => e.title), [
      'Klausur Netztechnik',
    ]);
    // 2. Auto-kept callback fires for the Undo SnackBar.
    expect(autoKeptEvents, hasLength(1));
    expect(autoKeptEvents.single.single.newTitle, 'Klausur Netztechnik');
    // 3. Diff reports an update rather than a false removal!
    expect(diffs, hasLength(1));
    expect(diffs.single.removedEntries, isEmpty);
    expect(diffs.single.addedEntries, isEmpty);
    expect(diffs.single.updatedEntries, hasLength(1));
    expect(diffs.single.updatedEntries.single.properties, ['title']);
    // 4. Native Android widget SQL immediately sees the renamed exam.
    final nativeRows = await db.rawQuery(readNativeWidgetSql(), [
      start.millisecondsSinceEpoch,
      end.millisecondsSinceEpoch,
    ]);
    expect(nativeRows.map((r) => r['title']), ['Klausur Netztechnik']);
    // 5. Stale old title was cleaned up from TimetableModuleSelections.
    final reloaded = await repository.load();
    expect(reloaded[1].exceptions, {'Klausur Netztechnik'});

    // 6. Tapping Undo hides the renamed title and suppresses re-adding it.
    await provider.revertAutoKeptRenames(autoKeptEvents.single);
    sources.usePerformanceFixtureSource(remote);
    final afterUndo = await provider.getCachedSchedule(start, end);
    expect(afterUndo.entries, isEmpty);

    // Replaying the old title and renaming it again stays suppressed.
    autoKeptEvents.clear();
    remote.entries = [
      remote.entries.single.copyWith(title: 'Klausur Netztechnik  KA-TINF25B6'),
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());
    remote.entries = [
      remote.entries.single.copyWith(title: 'Klausur Netztechnik'),
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());
    expect(autoKeptEvents, isEmpty);
    expect((await provider.getCachedSchedule(start, end)).entries, isEmpty);
  });

  test('uncertain rename persists across restart and resolves cleanly on Show or Ignore', () async {
    final start = DateTime(2026, 12, 7);
    final end = DateTime(2026, 12, 14);
    final slotStart = DateTime(2026, 12, 8, 9);
    final slotEnd = DateTime(2026, 12, 8, 11);

    remote.entries = [
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Klausur Netztechnik  KA-TINF25B6',
        start: slotStart,
        end: slotEnd,
        details: '',
        professor: '',
        room: 'E001',
        type: ScheduleEntryType.Exam,
      ),
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());

    // Same slot, completely rewritten title -> uncertain candidate.
    remote.entries = [
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Prüfung NT',
        start: slotStart,
        end: slotEnd,
        details: '',
        professor: '',
        room: 'E001',
        type: ScheduleEntryType.Exam,
      ),
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());

    // Survives restart via a fresh TimetableRepository instance.
    final restartedRepo = TimetableRepository(access, preferences);
    final pending = await restartedRepo.loadPendingRenames();
    expect(pending, hasLength(1));
    expect(pending.single.oldTitle, 'Klausur Netztechnik  KA-TINF25B6');
    expect(pending.single.newTitle, 'Prüfung NT');

    // Accepting shows it in both Flutter and native widget SQL, and clears pending.
    await provider.acceptPendingRename(pending.single);
    sources.usePerformanceFixtureSource(remote);

    expect(await repository.loadPendingRenames(), isEmpty);
    final visible = await provider.getCachedSchedule(start, end);
    expect(visible.entries.map((e) => e.title), ['Prüfung NT']);
    final nativeRows = await db.rawQuery(readNativeWidgetSql(), [
      start.millisecondsSinceEpoch,
      end.millisecondsSinceEpoch,
    ]);
    expect(nativeRows.map((r) => r['title']), ['Prüfung NT']);
  });

  test('ignoring an uncertain rename suppresses future re-prompts', () async {
    final start = DateTime(2026, 12, 7);
    final end = DateTime(2026, 12, 14);
    final slotStart = DateTime(2026, 12, 8, 9);
    final slotEnd = DateTime(2026, 12, 8, 11);

    remote.entries = [
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Klausur Netztechnik  KA-TINF25B6',
        start: slotStart,
        end: slotEnd,
        details: '',
        professor: '',
        room: '',
        type: ScheduleEntryType.Exam,
      ),
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());

    remote.entries = [
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Prüfung NT',
        start: slotStart,
        end: slotEnd,
        details: '',
        professor: '',
        room: '',
        type: ScheduleEntryType.Exam,
      ),
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());

    final pending = await provider.loadPendingRenames();
    expect(pending, hasLength(1));

    await provider.dismissPendingRename(pending.single);
    expect(await provider.loadPendingRenames(), isEmpty);

    // Even if the old title reappears and re-renames to the same ignored pair,
    // dismissed status prevents re-prompting.
    remote.entries = [
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Klausur Netztechnik  KA-TINF25B6',
        start: slotStart,
        end: slotEnd,
        details: '',
        professor: '',
        room: '',
        type: ScheduleEntryType.Exam,
      ),
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());
    remote.entries = [
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Prüfung NT',
        start: slotStart,
        end: slotEnd,
        details: '',
        professor: '',
        room: '',
        type: ScheduleEntryType.Exam,
      ),
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());
    expect(await provider.loadPendingRenames(), isEmpty);
  });

  test('reminders survive auto-rename migration and pending uncertain rename without deletion', () async {
    final start = DateTime(2026, 12, 7);
    final end = DateTime(2026, 12, 14);
    final slotStart = DateTime(2026, 12, 8, 9);
    final slotEnd = DateTime(2026, 12, 8, 11);
    final now = DateTime(2026, 12, 7, 8);

    final reminders = ClassReminderRepository(access);
    await reminders.saveRule(
      ClassReminderRule(
        id: ClassReminderIdentity.ruleId(
          scope: ClassReminderScope.recurring,
          canonicalTitle: CanonicalClassName.fromTitle(
            'Klausur Netztechnik  KA-TINF25B6',
          ),
          sourceIdentity: secondaryId,
        ),
        scope: ClassReminderScope.recurring,
        canonicalTitle: CanonicalClassName.fromTitle(
          'Klausur Netztechnik  KA-TINF25B6',
        ),
        offset: const Duration(minutes: 15),
        sourceIdentity: secondaryId,
      ),
    );

    remote.entries = [
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Klausur Netztechnik  KA-TINF25B6',
        start: slotStart,
        end: slotEnd,
        details: '',
        professor: '',
        room: 'E001',
        type: ScheduleEntryType.Exam,
      ),
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());

    // Auto-rename migrates the recurring reminder rule.
    remote.entries = [
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Klausur Netztechnik',
        start: slotStart,
        end: slotEnd,
        details: '',
        professor: '',
        room: 'E001',
        type: ScheduleEntryType.Exam,
      ),
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());
    final migratedRules = await reminders.loadRelevantRules(
      sourceIdentity: secondaryId,
      now: now,
    );
    expect(migratedRules.map((r) => r.canonicalTitle), ['Klausur Netztechnik']);

    // One-time reminder stays protected while an uncertain rename is pending.
    await reminders.saveRule(
      ClassReminderRule(
        id: ClassReminderIdentity.ruleId(
          scope: ClassReminderScope.oneTime,
          canonicalTitle: 'Klausur Netztechnik',
          sourceIdentity: secondaryId,
          occurrenceStart: slotStart,
        ),
        scope: ClassReminderScope.oneTime,
        canonicalTitle: 'Klausur Netztechnik',
        offset: const Duration(minutes: 30),
        sourceIdentity: secondaryId,
        occurrenceStart: slotStart,
        occurrenceEnd: slotEnd,
      ),
    );
    remote.entries = [
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Prüfung NT',
        start: slotStart,
        end: slotEnd,
        details: '',
        professor: '',
        room: 'E001',
        type: ScheduleEntryType.Exam,
      ),
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());
    final pending = await provider.loadPendingRenames();
    expect(pending, hasLength(1));

    final coordinator = ClassReminderCoordinator(
      repository: reminders,
      scheduler: _NoopScheduler(),
      now: () => now,
    );
    // Even with another visible class at the same start time, pending
    // protection prevents reassigning or deleting the one-time reminder.
    await coordinator.reconcile(
      schedule: Schedule.fromList([
        ScheduleEntry(
          sourceIdentity: secondaryId,
          title: 'Other Visible Class',
          start: slotStart,
          end: slotEnd,
          details: '',
          professor: '',
          room: 'B101',
          type: ScheduleEntryType.Class,
        ),
      ]),
      start: start,
      end: end,
      sourceIdentity: secondaryId,
      protectedCanonicalTitles: {
        CanonicalClassName.fromTitle(pending.single.oldTitle),
      },
    );
    final remainingRules = await reminders.loadRelevantRules(
      sourceIdentity: secondaryId,
      now: now,
    );
    final oneTimeRules = remainingRules
        .where((r) => r.scope == ClassReminderScope.oneTime)
        .toList();
    expect(oneTimeRules, hasLength(1));
    expect(oneTimeRules.single.canonicalTitle, 'Klausur Netztechnik');

    // Dismissing removes the pending row; a stale Show call must not add
    // the candidate even if its entry is still cached.
    await provider.dismissPendingRename(pending.single);
    await provider.acceptPendingRename(pending.single);
    expect((await repository.load())[1].exceptions, {'Klausur Netztechnik'});

    // Re-create a pending row and verify pruning notifies when entry vanishes.
    await db.insert(
      'PendingTimetableRenames',
      pending.single.toRow(status: PendingTimetableRename.statusPending),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    var notified = 0;
    provider.addPendingRenamesChangedCallback(() => notified++);
    remote.entries = const [];
    await provider.getUpdatedSchedule(start, end, CancellationToken());
    expect(notified, 1);
    expect(await provider.loadPendingRenames(), isEmpty);
  });

  test('partial rename does not duplicate one-time reminders and Undo restores them', () async {
    final start = DateTime(2026, 12, 7);
    final end = DateTime(2026, 12, 14);
    final monStart = DateTime(2026, 12, 7, 9);
    final wedStart = DateTime(2026, 12, 9, 9);
    final now = DateTime(2026, 12, 6, 8);
    final reminders = ClassReminderRepository(access);
    final oldCanonical = CanonicalClassName.fromTitle(
      'Klausur Netztechnik  KA-TINF25B6',
    );
    await reminders.saveRule(
      ClassReminderRule(
        id: ClassReminderIdentity.ruleId(
          scope: ClassReminderScope.oneTime,
          canonicalTitle: oldCanonical,
          sourceIdentity: secondaryId,
          occurrenceStart: wedStart,
        ),
        scope: ClassReminderScope.oneTime,
        canonicalTitle: oldCanonical,
        offset: const Duration(minutes: 15),
        sourceIdentity: secondaryId,
        occurrenceStart: wedStart,
        occurrenceEnd: wedStart.add(const Duration(hours: 2)),
      ),
    );
    remote.entries = [
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Klausur Netztechnik  KA-TINF25B6',
        start: monStart,
        end: monStart.add(const Duration(hours: 2)),
        details: '',
        professor: '',
        room: 'E001',
        type: ScheduleEntryType.Exam,
      ),
      ScheduleEntry(
        sourceIdentity: secondaryId,
        title: 'Klausur Netztechnik  KA-TINF25B6',
        start: wedStart,
        end: wedStart.add(const Duration(hours: 2)),
        details: '',
        professor: '',
        room: 'E001',
        type: ScheduleEntryType.Exam,
      ),
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());

    // Only Monday is renamed; Wednesday keeps the old title -> Wed one-time
    // reminder must stay single and attached to the old title.
    final autoKept = <AutoAppliedTimetableRename>[];
    provider.addAutoKeptRenamesCallback(autoKept.addAll);
    remote.entries = [
      remote.entries.first.copyWith(title: 'Klausur Netztechnik'),
      remote.entries.last,
    ];
    await provider.getUpdatedSchedule(start, end, CancellationToken());
    final rulesAfterPartial = await reminders.loadRelevantRules(
      sourceIdentity: secondaryId,
      now: now,
    );
    expect(rulesAfterPartial, hasLength(1));
    expect(rulesAfterPartial.single.canonicalTitle, oldCanonical);

    // Full rename migrates the remaining one-time rule and cleans up the old
    // selection without firing a duplicate SnackBar, and Undo restores it.
    remote.entries = [
      remote.entries.first,
      remote.entries.last.copyWith(title: 'Klausur Netztechnik'),
    ];
    final secondAutoKept = <AutoAppliedTimetableRename>[];
    provider.addAutoKeptRenamesCallback(secondAutoKept.addAll);
    await provider.getUpdatedSchedule(start, end, CancellationToken());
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
