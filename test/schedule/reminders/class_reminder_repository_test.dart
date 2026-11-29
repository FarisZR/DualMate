import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/schedule/reminders/class_reminder.dart';
import 'package:dualmate/schedule/reminders/class_reminder_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late ClassReminderRepository repository;
  final now = DateTime(2026, 7, 20, 10);
  final later = now.add(const Duration(days: 1));

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    db = await DatabaseAccess.open(
      inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repository = ClassReminderRepository(DatabaseAccess(database: db));
  });
  tearDown(() => db.close());

  ClassReminderRule rule(
    String id, {
    DateTime? start,
    String source = 'rapla:a',
  }) {
    return ClassReminderRule(
      id: id,
      scope: start == null
          ? ClassReminderScope.recurring
          : ClassReminderScope.oneTime,
      canonicalTitle: 'Mathematik',
      offset: const Duration(minutes: 15),
      sourceIdentity: source,
      occurrenceStart: start,
      occurrenceEnd: start?.add(const Duration(hours: 1)),
    );
  }

  ScheduledClassNotification notification(String id, DateTime start) {
    return ScheduledClassNotification(
      ruleId: id,
      occurrenceIdentity: 'occurrence',
      sourceIdentity: 'rapla:a',
      notificationId: 42,
      scheduledTime: start.subtract(const Duration(minutes: 15)),
      classStart: start,
      contentFingerprint: 'fingerprint',
    );
  }

  test(
    'expiry removes past occurrence data and keeps recurring rules',
    () async {
      for (final entry in [
        rule('expired', start: now),
        rule('upcoming', start: later),
        rule('recurring'),
        rule('unrelated', source: 'ical:b'),
      ]) {
        await repository.saveRule(entry);
      }
      await repository.applyManifestChanges(
        upserts: [
          notification('expired', now),
          notification('upcoming', later),
        ],
        removals: [],
      );

      final result = await repository.deleteExpired(now);

      expect(result.oneTimeRules, 1);
      expect(result.manifestRows, 1);
      final rules = await repository.loadRelevantRules(
        sourceIdentity: 'rapla:a',
        now: now,
      );
      expect(
        rules.map((entry) => entry.id),
        unorderedEquals(['upcoming', 'recurring']),
      );
      expect(
        (await repository.loadManifestForSource('rapla:a')).single.ruleId,
        'upcoming',
      );
    },
  );

  test('source cleanup preserves rules if manifest deletion fails', () async {
    await repository.saveRule(rule('recurring'));
    await repository.applyManifestChanges(
      upserts: [notification('recurring', later)],
      removals: [],
    );
    await db.execute("""
      CREATE TRIGGER reject_manifest_delete BEFORE DELETE ON ScheduledClassNotifications
      BEGIN SELECT RAISE(ABORT, 'test rejection'); END
    """);

    await expectLater(
      repository.clearSource('rapla:a'),
      throwsA(isA<DatabaseException>()),
    );

    expect(
      await repository.loadRelevantRules(sourceIdentity: 'rapla:a', now: now),
      hasLength(1),
    );
    expect(await repository.loadManifestForSource('rapla:a'), hasLength(1));
  });

  test('manifest replacement removes only the matching occurrence', () async {
    final earlier = notification('previous', now);
    final upcoming = notification('retained', later);
    final added = notification('new', later);
    await repository.applyManifestChanges(
      upserts: [earlier, upcoming],
      removals: [],
    );

    await repository.applyManifestChanges(
      upserts: [added],
      removals: [earlier],
    );

    final manifest = await repository.loadManifestForSource('rapla:a');
    expect(
      manifest.map((row) => row.ruleId),
      unorderedEquals(['new', 'retained']),
    );
  });
}
