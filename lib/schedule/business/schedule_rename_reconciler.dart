import 'dart:math';

import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/schedule/model/pending_timetable_rename.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_marker_event.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/schedule/reminders/canonical_class_name.dart';

class ScheduleRenameReconciliationResult {
  final List<AutoAppliedTimetableRename> autoApplied;
  final List<PendingTimetableRename> uncertain;

  const ScheduleRenameReconciliationResult({
    this.autoApplied = const [],
    this.uncertain = const [],
  });

  List<AutoAppliedTimetableRename> get autoKept =>
      autoApplied.where((item) => item.included && item.newlyAdded).toList();

  bool get isEmpty => autoApplied.isEmpty && uncertain.isEmpty;
}

class ScheduleRenameReconciler {
  ScheduleRenameReconciliationResult reconcile({
    required List<TimetableConfiguration> sources,
    required Schedule previous,
    required Schedule updated,
    Set<TimetableRenameKey> dismissedKeys = const {},
    DateTime? now,
  }) {
    if (sources.isEmpty || previous.entries.isEmpty || updated.entries.isEmpty) {
      return const ScheduleRenameReconciliationResult();
    }
    final timestamp = now ?? DateTime.now();
    final primaryId = sources.first.id;
    final bySourcePrev = _groupBySource(previous.entries, primaryId);
    final bySourceNext = _groupBySource(updated.entries, primaryId);
    final autoApplied = <TimetableRenameKey, AutoAppliedTimetableRename>{};
    final uncertain = <TimetableRenameKey, PendingTimetableRename>{};

    for (final source in sources) {
      final prev = bySourcePrev[source.id];
      final next = bySourceNext[source.id];
      if (source.exceptions.isEmpty || prev == null || next == null) continue;
      _SourceReconciler(
        source: source,
        dismissedKeys: dismissedKeys,
        now: timestamp,
        autoApplied: autoApplied,
        uncertain: uncertain,
      ).reconcile(prev, next);
    }

    return ScheduleRenameReconciliationResult(
      autoApplied: autoApplied.values.toList(),
      uncertain: uncertain.values.toList(),
    );
  }

  Map<String, List<ScheduleEntry>> _groupBySource(
    List<ScheduleEntry> entries,
    String primaryId,
  ) {
    final grouped = <String, List<ScheduleEntry>>{};
    for (final entry in entries) {
      if (ScheduleMarkerEvent.isMarkerEntry(entry)) continue;
      final id = entry.sourceIdentity.isEmpty ? primaryId : entry.sourceIdentity;
      grouped.putIfAbsent(id, () => []).add(entry);
    }
    return grouped;
  }
}

typedef _ScoredMatch = ({
  int oldIndex,
  int newIndex,
  ScheduleEntry oldEntry,
  ScheduleEntry newEntry,
  int score,
  bool isHighConfidence,
  int distanceMinutes,
});

typedef _TitleInfo = ({
  String baseLower,
  Set<String> suffixCodes,
  Set<String> tokenSet,
  String normalized,
});

class _SourceReconciler {
  static const _stopWords = {
    'klausur', 'pruefung', 'prüfung', 'vorlesung', 'uebung', 'übung',
    'tutorium', 'praktikum', 'seminar', 'online', 'labor', 'termin',
    'veranstaltung', 'exam', 'lecture', 'class', 'test',
  };
  static final _tokenPattern = RegExp(r'[a-z0-9äöüß]+', caseSensitive: false);
  static final _codeSplitPattern = RegExp(r'[\s,;/]+');

  final TimetableConfiguration source;
  final Set<TimetableRenameKey> dismissedKeys;
  final DateTime now;
  final Map<TimetableRenameKey, AutoAppliedTimetableRename> autoApplied;
  final Map<TimetableRenameKey, PendingTimetableRename> uncertain;
  final Map<String, _TitleInfo> _titleInfoCache = {};

  _SourceReconciler({
    required this.source,
    required this.dismissedKeys,
    required this.now,
    required this.autoApplied,
    required this.uncertain,
  });

  void reconcile(List<ScheduleEntry> prevEntries, List<ScheduleEntry> nextEntries) {
    final remainingNext = List<ScheduleEntry>.from(nextEntries);
    final remainingPrev = _matchExternalIds(prevEntries, remainingNext);
    final prevByTitle = _groupByTitle(remainingPrev);
    final nextByTitle = _groupByTitle(remainingNext);

    final vanishedOld = [
      for (final title in source.exceptions)
        if (prevByTitle[title] case final oldList?)
          ..._unmatchedLeft(oldList, nextByTitle[title] ?? const []),
    ];
    final appearedNew = [
      for (final entry in nextByTitle.entries)
        ..._unmatchedLeft(entry.value, prevByTitle[entry.key] ?? const []),
    ];
    if (vanishedOld.isEmpty || appearedNew.isEmpty) return;

    _recordMatches(_buildCandidates(vanishedOld, appearedNew));
  }

  List<ScheduleEntry> _matchExternalIds(
    List<ScheduleEntry> previous,
    List<ScheduleEntry> remainingNext,
  ) {
    final remainingPrev = <ScheduleEntry>[];
    final pendingUid = <ScheduleEntry>[];
    for (final oldEntry in previous) {
      final uid = oldEntry.externalId;
      if (uid == null || uid.isEmpty) {
        remainingPrev.add(oldEntry);
        continue;
      }
      final exact = remainingNext.indexWhere(
        (c) => c.externalId == uid && _isExactSlot(oldEntry, c),
      );
      if (exact != -1) {
        _recordAuto(oldEntry.title, remainingNext.removeAt(exact).title);
      } else {
        pendingUid.add(oldEntry);
      }
    }
    for (final oldEntry in pendingUid) {
      final index = _nearestIndex(
        remainingNext,
        oldEntry.start,
        (c) => c.externalId == oldEntry.externalId,
      );
      if (index == -1) {
        remainingPrev.add(oldEntry);
      } else {
        _recordAuto(oldEntry.title, remainingNext.removeAt(index).title);
      }
    }
    return remainingPrev;
  }

  void _recordAuto(String oldTitle, String newTitle) {
    if (oldTitle == newTitle || !source.exceptions.contains(oldTitle)) return;
    final key = (source.id, oldTitle, newTitle);
    if (dismissedKeys.contains(key)) return;
    autoApplied.putIfAbsent(
      key,
      () => AutoAppliedTimetableRename(
        sourceIdentity: source.id,
        oldTitle: oldTitle,
        newTitle: newTitle,
        included: !source.includeAll,
        newlyAdded: !source.exceptions.contains(newTitle),
      ),
    );
    uncertain.remove(key);
  }

  Map<String, List<ScheduleEntry>> _groupByTitle(List<ScheduleEntry> entries) {
    final grouped = <String, List<ScheduleEntry>>{};
    for (final e in entries) {
      grouped.putIfAbsent(e.title, () => []).add(e);
    }
    return grouped;
  }

  List<ScheduleEntry> _unmatchedLeft(
    List<ScheduleEntry> left,
    List<ScheduleEntry> right,
  ) {
    if (right.isEmpty) return List<ScheduleEntry>.from(left);
    final pool = List<ScheduleEntry>.from(right);
    final pending = <ScheduleEntry>[];
    for (final entry in left) {
      final exact = pool.indexWhere((other) => _isExactSlot(entry, other));
      if (exact != -1) {
        pool.removeAt(exact);
      } else {
        pending.add(entry);
      }
    }
    final unmatched = <ScheduleEntry>[];
    for (final entry in pending) {
      final nearest = _nearestIndex(pool, entry.start);
      if (nearest == -1) {
        unmatched.add(entry);
      } else {
        pool.removeAt(nearest);
      }
    }
    return unmatched;
  }

  int _nearestIndex(
    List<ScheduleEntry> list,
    DateTime target, [
    bool Function(ScheduleEntry)? test,
  ]) {
    var best = -1;
    Duration? bestDelta;
    for (var i = 0; i < list.length; i++) {
      if (test != null && !test(list[i])) continue;
      final delta = list[i].start.difference(target).abs();
      if (bestDelta == null || delta < bestDelta) {
        bestDelta = delta;
        best = i;
      }
    }
    return best;
  }

  List<_ScoredMatch> _buildCandidates(
    List<ScheduleEntry> vanishedOld,
    List<ScheduleEntry> appearedNew,
  ) {
    final candidates = <_ScoredMatch>[];
    for (var i = 0; i < vanishedOld.length; i++) {
      for (var j = 0; j < appearedNew.length; j++) {
        final oldEntry = vanishedOld[i];
        final newEntry = appearedNew[j];
        if (oldEntry.title == newEntry.title ||
            dismissedKeys.contains((source.id, oldEntry.title, newEntry.title))) {
          continue;
        }
        final match = _scorePair(i, j, oldEntry, newEntry);
        if (match != null) candidates.add(match);
      }
    }
    candidates.sort(
      (a, b) => a.score != b.score
          ? b.score.compareTo(a.score)
          : a.distanceMinutes.compareTo(b.distanceMinutes),
    );
    return candidates;
  }

  void _recordMatches(List<_ScoredMatch> candidates) {
    final usedOld = <int>{};
    final usedNew = <int>{};
    for (final match in candidates) {
      if (usedOld.contains(match.oldIndex) || usedNew.contains(match.newIndex)) {
        continue;
      }
      usedOld.add(match.oldIndex);
      usedNew.add(match.newIndex);
      if (match.isHighConfidence) {
        _recordAuto(match.oldEntry.title, match.newEntry.title);
      } else {
        final key = (source.id, match.oldEntry.title, match.newEntry.title);
        if (autoApplied.containsKey(key)) continue;
        final existing = uncertain[key];
        if (existing == null ||
            match.newEntry.start.isBefore(existing.candidateStart)) {
          uncertain[key] = PendingTimetableRename(
            sourceIdentity: source.id,
            oldTitle: match.oldEntry.title,
            newTitle: match.newEntry.title,
            candidateStart: match.newEntry.start,
            candidateEnd: match.newEntry.end,
            createdAt: now,
          );
        }
      }
    }
  }

  _ScoredMatch? _scorePair(
    int oldIndex,
    int newIndex,
    ScheduleEntry oldEntry,
    ScheduleEntry newEntry,
  ) {
    if (_hasConflictingUid(oldEntry, newEntry) ||
        !_isCompatibleType(oldEntry, newEntry)) {
      return null;
    }
    final infoOld = _titleInfo(oldEntry.title);
    final infoNew = _titleInfo(newEntry.title);
    if (infoOld.suffixCodes.isNotEmpty &&
        infoNew.suffixCodes.isNotEmpty &&
        infoOld.suffixCodes.intersection(infoNew.suffixCodes).isEmpty) {
      return null;
    }

    final sameCanonical =
        infoOld.baseLower.isNotEmpty && infoOld.baseLower == infoNew.baseLower;
    final exactSlot = _isExactSlot(oldEntry, newEntry);
    final sameSlot = exactSlot || _stronglyOverlapsSameDay(oldEntry, newEntry);
    final titleSimilar = sameCanonical || _areTitlesSimilar(infoOld, infoNew);
    final canPrompt =
        !source.includeAll && !source.exceptions.contains(newEntry.title);

    final (baseScore, isHighConfidence) = switch ((
      sameCanonical,
      sameSlot,
      titleSimilar,
      canPrompt,
    )) {
      (true, _, _, _) => (95, true),
      (false, true, true, _) => (85, true),
      (false, true, false, true) => (60, false),
      (false, false, true, true) => (55, false),
      _ => (null, false),
    };
    if (baseScore == null) return null;

    final bonus =
        (exactSlot ? 4 : 0) +
        (oldEntry.room.isNotEmpty && oldEntry.room == newEntry.room ? 2 : 0) +
        (oldEntry.professor.isNotEmpty && oldEntry.professor == newEntry.professor
            ? 2
            : 0);
    return (
      oldIndex: oldIndex,
      newIndex: newIndex,
      oldEntry: oldEntry,
      newEntry: newEntry,
      score: baseScore + bonus,
      isHighConfidence: isHighConfidence,
      distanceMinutes: oldEntry.start.difference(newEntry.start).abs().inMinutes,
    );
  }

  bool _hasConflictingUid(ScheduleEntry a, ScheduleEntry b) =>
      (a.externalId?.isNotEmpty ?? false) &&
      (b.externalId?.isNotEmpty ?? false) &&
      a.externalId != b.externalId;

  bool _isExactSlot(ScheduleEntry a, ScheduleEntry b) =>
      a.start.isAtSameMomentAs(b.start) && a.end.isAtSameMomentAs(b.end);

  bool _isCompatibleType(ScheduleEntry a, ScheduleEntry b) {
    if (a.type == b.type ||
        a.type == ScheduleEntryType.Unknown ||
        b.type == ScheduleEntryType.Unknown) {
      return true;
    }
    const lecture = {ScheduleEntryType.Class, ScheduleEntryType.Online};
    return lecture.contains(a.type) && lecture.contains(b.type);
  }

  _TitleInfo _titleInfo(String title) => _titleInfoCache.putIfAbsent(title, () {
    final canonical = CanonicalClassName.fromTitle(title);
    final base = CanonicalClassName.removeCourseCodeSuffix(canonical);
    final baseLower = base.toLowerCase();
    final tokens = _tokenPattern
        .allMatches(baseLower)
        .map((m) => m.group(0)!)
        .where((t) => t.length >= 2 && !_stopWords.contains(t))
        .toList();
    return (
      baseLower: baseLower,
      suffixCodes: (CanonicalClassName.courseCodeSuffix(canonical) ?? '')
          .split(_codeSplitPattern)
          .where((token) => token.isNotEmpty)
          .toSet(),
      tokenSet: tokens.toSet(),
      normalized: tokens.join(' '),
    );
  });

  bool _stronglyOverlapsSameDay(ScheduleEntry a, ScheduleEntry b) {
    if (!isAtSameDay(a.start, b.start)) return false;
    final start = a.start.isAfter(b.start) ? a.start : b.start;
    final end = a.end.isBefore(b.end) ? a.end : b.end;
    final overlap = end.difference(start).inMilliseconds;
    final minDur = min(
      a.end.difference(a.start).inMilliseconds,
      b.end.difference(b.start).inMilliseconds,
    );
    return overlap > 0 && minDur > 0 && overlap * 2 >= minDur;
  }

  bool _areTitlesSimilar(_TitleInfo a, _TitleInfo b) {
    if (a.tokenSet.isEmpty || b.tokenSet.isEmpty) return false;
    final shared = a.tokenSet.intersection(b.tokenSet).length;
    if (shared > 0) {
      if ((2 * shared) / (a.tokenSet.length + b.tokenSet.length) >= 0.5) {
        return true;
      }
      if (shared == min(a.tokenSet.length, b.tokenSet.length)) {
        final shorter =
            a.tokenSet.length <= b.tokenSet.length ? a.normalized : b.normalized;
        if (shorter.length >= 4) return true;
      }
    }
    return a.normalized.length >= 4 &&
        b.normalized.length >= 4 &&
        1 -
                (_levenshtein(a.normalized, b.normalized) /
                    max(a.normalized.length, b.normalized.length)) >=
            0.78;
  }

  int _levenshtein(String s, String t) {
    if (s == t) return 0;
    var prev = List<int>.generate(t.length + 1, (i) => i);
    var curr = List<int>.filled(t.length + 1, 0);
    for (var i = 0; i < s.length; i++) {
      curr[0] = i + 1;
      for (var j = 0; j < t.length; j++) {
        final cost = s.codeUnitAt(i) == t.codeUnitAt(j) ? 0 : 1;
        curr[j + 1] = min(min(curr[j] + 1, prev[j + 1] + 1), prev[j] + cost);
      }
      (prev, curr) = (curr, prev);
    }
    return prev[t.length];
  }
}
