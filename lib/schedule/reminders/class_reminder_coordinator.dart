import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/reminders/canonical_class_name.dart';
import 'package:dualmate/schedule/reminders/class_reminder.dart';
import 'package:dualmate/schedule/reminders/class_reminder_repository.dart';
import 'package:dualmate/schedule/reminders/class_reminder_scheduler.dart';

class ReminderReconciliationResult {
  final int scheduleEntriesExamined;
  final int reminderRulesLoaded;
  final int manifestRowsLoaded;
  final int alarmsScheduled;
  final int alarmsCancelled;
  final int expiredRowsDeleted;

  const ReminderReconciliationResult({
    this.scheduleEntriesExamined = 0,
    this.reminderRulesLoaded = 0,
    this.manifestRowsLoaded = 0,
    this.alarmsScheduled = 0,
    this.alarmsCancelled = 0,
    this.expiredRowsDeleted = 0,
  });
}

/// The sync queue processes one source and date window at a time. Devices
/// with a global limit also need to account for alarms from other windows.
class ReminderCapacity {
  final int slots;
  final Future<List<ScheduledClassNotification>> Function(DateTime)
  loadManifest;
  final Future<Set<int>> Function() pendingIds;

  const ReminderCapacity({
    required this.slots,
    required this.loadManifest,
    required this.pendingIds,
  });
}

class ClassReminderCoordinator {
  static const Duration _oneTimeMoveWindow = Duration(days: 3);

  final ClassReminderRepositoryApi _repository;
  final ClassReminderScheduler _scheduler;
  final DateTime Function() _now;
  final ReminderCapacity? capacity;

  ClassReminderCoordinator({
    required ClassReminderRepositoryApi repository,
    required ClassReminderScheduler scheduler,
    this.capacity,
    DateTime Function()? now,
  }) : _repository = repository,
       _scheduler = scheduler,
       _now = now ?? DateTime.now;

  // ignore: cyclomatic-complexity
  Future<ReminderReconciliationResult> reconcile({
    required Schedule schedule,
    required DateTime start,
    required DateTime end,
    required String sourceIdentity,
    Set<String> protectedCanonicalTitles = const {},
  }) async {
    final now = _now();
    var expiredRowsDeleted = 0;
    try {
      expiredRowsDeleted = (await _repository.deleteExpired(now)).total;
    } catch (_) {
      // Cleanup is best-effort and must never block schedule reconciliation.
    }

    final rules = await _repository.loadRelevantRules(
      sourceIdentity: sourceIdentity,
      now: now,
    );
    final entries = rules.isEmpty
        ? const <ScheduleEntry>[]
        : schedule.entries
              .where(
                (entry) =>
                    entry.start.isBefore(end) &&
                    entry.end.isAfter(start) &&
                    entry.start.isAfter(now),
              )
              .toList(growable: false);
    final canonicalByEntry = <ScheduleEntry, String>{
      for (final entry in entries)
        entry: CanonicalClassName.fromTitle(entry.title),
    };

    final desired = <String, _DesiredNotification>{};
    final movedOneTimeRules = <ClassReminderRule>[];
    final removedOneTimeRuleIds = <String>[];
    for (final rule in rules) {
      final isProtected = protectedCanonicalTitles.contains(
        rule.canonicalTitle,
      );
      final oneTimeMatch = rule.isOneTime
          ? _matchOneTime(
              rule,
              entries,
              canonicalByEntry,
              protected: isProtected,
            )
          : null;
      final matches = rule.scope == ClassReminderScope.recurring
          ? entries
                .where(
                  (entry) => canonicalByEntry[entry] == rule.canonicalTitle,
                )
                .toList(growable: false)
          : oneTimeMatch!.entries;

      if (rule.isOneTime && matches.isEmpty && oneTimeMatch!.confirmedMissing) {
        final originalStart = rule.occurrenceStart;
        if (originalStart != null &&
            !originalStart.isBefore(start) &&
            originalStart.isBefore(end)) {
          removedOneTimeRuleIds.add(rule.id);
        }
      }

      for (final entry in matches) {
        final canonicalTitle = canonicalByEntry[entry]!;
        if (rule.isOneTime &&
            (rule.occurrenceStart != entry.start ||
                rule.canonicalTitle != canonicalTitle)) {
          movedOneTimeRules.add(
            ClassReminderRule(
              id: rule.id,
              scope: rule.scope,
              canonicalTitle: canonicalTitle,
              offset: rule.offset,
              sourceIdentity: rule.sourceIdentity,
              occurrenceStart: entry.start,
              occurrenceEnd: entry.end,
            ),
          );
        }

        final scheduledTime = entry.start.subtract(rule.offset);
        if (!scheduledTime.isAfter(now)) continue;
        final occurrenceIdentity = ClassReminderIdentity.occurrence(
          canonicalTitle: canonicalTitle,
          occurrenceStart: entry.start,
          sourceIdentity: sourceIdentity,
        );
        final notificationId = ClassReminderIdentity.notificationId(
          ruleId: rule.id,
          occurrenceStart: entry.start,
          sourceIdentity: sourceIdentity,
        );
        final manifest = ScheduledClassNotification(
          ruleId: rule.id,
          occurrenceIdentity: occurrenceIdentity,
          sourceIdentity: sourceIdentity,
          notificationId: notificationId,
          scheduledTime: scheduledTime,
          classStart: entry.start,
          contentFingerprint: contentFingerprint(
            title: entry.title,
            start: entry.start,
            room: entry.room,
            offset: rule.offset,
          ),
        );
        desired[_manifestKey(manifest)] = _DesiredNotification(
          manifest: manifest,
          request: ClassReminderNotificationRequest(
            notificationId: notificationId,
            className: entry.title,
            classStart: entry.start,
            scheduledTime: scheduledTime,
            offset: rule.offset,
            room: entry.room,
            occurrenceIdentity: occurrenceIdentity,
          ),
        );
      }
    }

    final existingRows = await _repository.loadManifestForWindow(
      sourceIdentity: sourceIdentity,
      start: start,
      end: end,
    );
    final existing = {for (final row in existingRows) _manifestKey(row): row};
    final removals = <ScheduledClassNotification>[];
    final upserts = <ScheduledClassNotification>[];
    final requests = <ClassReminderNotificationRequest>[];

    final pendingIds = await _limitAlarms(now, desired, existing, removals);
    for (final entry in existing.entries) {
      final wanted = desired[entry.key]?.manifest;
      if (wanted == null || !_manifestMatches(entry.value, wanted)) {
        removals.add(entry.value);
      }
    }
    for (final entry in desired.entries) {
      final old = existing[entry.key];
      if (old == null ||
          !_manifestMatches(old, entry.value.manifest) ||
          pendingIds?.contains(old.notificationId) == false) {
        upserts.add(entry.value.manifest);
        requests.add(entry.value.request);
      }
    }

    for (final row in removals) {
      await _scheduler.cancel(row.notificationId);
    }
    for (final request in requests) {
      await _scheduler.schedule(request);
    }
    if (upserts.isNotEmpty || removals.isNotEmpty) {
      await _repository.applyManifestChanges(
        upserts: upserts,
        removals: removals,
      );
    }
    if (movedOneTimeRules.isNotEmpty || removedOneTimeRuleIds.isNotEmpty) {
      await _repository.applyRuleChanges(
        upserts: movedOneTimeRules,
        removedRuleIds: removedOneTimeRuleIds,
      );
    }

    return ReminderReconciliationResult(
      scheduleEntriesExamined: entries.length,
      reminderRulesLoaded: rules.length,
      manifestRowsLoaded: existingRows.length,
      alarmsScheduled: requests.length,
      alarmsCancelled: removals.length,
      expiredRowsDeleted: expiredRowsDeleted,
    );
  }

  Future<Set<int>?> _limitAlarms(
    DateTime now,
    Map<String, _DesiredNotification> desired,
    Map<String, ScheduledClassNotification> existing,
    List<ScheduledClassNotification> removals,
  ) async {
    final limit = capacity;
    if (limit == null || desired.isEmpty) return null;
    final pending = await limit.pendingIds();
    final all =
        [
          for (final row in await limit.loadManifest(now))
            if (!existing.containsKey(_manifestKey(row)) &&
                pending.contains(row.notificationId))
              row,
          for (final alarm in desired.values) alarm.manifest,
        ]..sort((a, b) {
          final time = a.scheduledTime.compareTo(b.scheduledTime);
          return time == 0
              ? a.notificationId.compareTo(b.notificationId)
              : time;
        });
    for (final row in all.skip(limit.slots)) {
      // Keep the rule. An alarm outside the budget can be scheduled when
      // sooner alarms have fired and must never appear in the manifest.
      if (desired.remove(_manifestKey(row)) == null) removals.add(row);
    }
    return pending;
  }

  Future<int> pauseWindow({
    required DateTime start,
    required DateTime end,
    required String sourceIdentity,
  }) async {
    final existing = await _repository.loadManifestForWindow(
      sourceIdentity: sourceIdentity,
      start: start,
      end: end,
    );
    for (final row in existing) {
      await _scheduler.cancel(row.notificationId);
    }
    if (existing.isNotEmpty) {
      await _repository.applyManifestChanges(
        upserts: const [],
        removals: existing,
      );
    }
    return existing.length;
  }

  static String contentFingerprint({
    required String title,
    required DateTime start,
    required String room,
    required Duration offset,
  }) {
    final input =
        '$title|${start.toUtc().millisecondsSinceEpoch}|$room|${offset.inMinutes}';
    var hash = 0x811c9dc5;
    for (final byte in input.codeUnits) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  _OneTimeMatchResult _matchOneTime(
    ClassReminderRule rule,
    List<ScheduleEntry> entries,
    Map<ScheduleEntry, String> canonicalByEntry, {
    bool protected = false,
  }) {
    final candidates = entries
        .where((entry) => canonicalByEntry[entry] == rule.canonicalTitle)
        .toList(growable: false);
    final originalStart = rule.occurrenceStart;
    if (originalStart == null) {
      return const _OneTimeMatchResult(confirmedMissing: true);
    }
    final sameTime = candidates.where((entry) => entry.start == originalStart);
    if (sameTime.isNotEmpty) {
      return _OneTimeMatchResult(entries: [sameTime.first]);
    }

    if (!protected) {
      final renamedAtSameTime = entries
          .where((entry) => entry.start == originalStart)
          .toList(growable: false);
      if (renamedAtSameTime.length == 1) {
        return _OneTimeMatchResult(entries: renamedAtSameTime);
      }
    }

    if (candidates.isEmpty) {
      return protected
          ? const _OneTimeMatchResult()
          : const _OneTimeMatchResult(confirmedMissing: true);
    }

    final sorted = List<ScheduleEntry>.from(candidates)
      ..sort(
        (left, right) => left.start
            .difference(originalStart)
            .abs()
            .compareTo(right.start.difference(originalStart).abs()),
      );
    final nearestDistance = sorted.first.start.difference(originalStart).abs();
    final tied =
        sorted.length > 1 &&
        sorted[1].start.difference(originalStart).abs() == nearestDistance;
    if (!tied && nearestDistance <= _oneTimeMoveWindow) {
      return _OneTimeMatchResult(entries: [sorted.first]);
    }

    // Preserve the rule when there are plausible same-title occurrences but
    // no unique safe rematch. A later authoritative refresh may disambiguate
    // it; silently deleting it would be irreversible.
    return const _OneTimeMatchResult();
  }

  static String _manifestKey(ScheduledClassNotification row) =>
      '${row.ruleId}|${row.occurrenceIdentity}';

  static bool _manifestMatches(
    ScheduledClassNotification old,
    ScheduledClassNotification wanted,
  ) =>
      old.notificationId == wanted.notificationId &&
      old.scheduledTime == wanted.scheduledTime &&
      old.classStart == wanted.classStart &&
      old.contentFingerprint == wanted.contentFingerprint;
}

class _DesiredNotification {
  final ScheduledClassNotification manifest;
  final ClassReminderNotificationRequest request;

  const _DesiredNotification({required this.manifest, required this.request});
}

class _OneTimeMatchResult {
  final List<ScheduleEntry> entries;
  final bool confirmedMissing;

  const _OneTimeMatchResult({
    this.entries = const [],
    this.confirmedMissing = false,
  });
}
