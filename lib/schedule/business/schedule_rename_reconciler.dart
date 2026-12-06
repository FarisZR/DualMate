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
  static const Set<String> _genericStopWords = {
    'klausur',
    'pruefung',
    'prüfung',
    'vorlesung',
    'uebung',
    'übung',
    'tutorium',
    'praktikum',
    'seminar',
    'online',
    'labor',
    'termin',
    'veranstaltung',
    'exam',
    'lecture',
    'class',
    'test',
  };

  static final RegExp _tokenPattern = RegExp(
    r'[a-z0-9äöüß]+',
    caseSensitive: false,
  );
  static final RegExp _codeSplitPattern = RegExp(r'[\s,;/]+');

  ScheduleRenameReconciliationResult reconcile({
    required List<TimetableConfiguration> sources,
    required Schedule previous,
    required Schedule updated,
    Set<TimetableRenameKey> dismissedKeys = const {},
    DateTime? now,
  }) {
    if (sources.isEmpty ||
        previous.entries.isEmpty ||
        updated.entries.isEmpty) {
      return const ScheduleRenameReconciliationResult();
    }

    final timestamp = now ?? DateTime.now();
    final primaryId = sources.first.id;
    final bySourcePrevious = _groupBySource(previous.entries, primaryId);
    final bySourceUpdated = _groupBySource(updated.entries, primaryId);

    final autoAppliedByKey = <TimetableRenameKey, AutoAppliedTimetableRename>{};
    final uncertainByKey = <TimetableRenameKey, PendingTimetableRename>{};

    for (final source in sources) {
      if (source.exceptions.isEmpty) continue;
      final prevEntries = bySourcePrevious[source.id];
      final nextEntries = bySourceUpdated[source.id];
      if (prevEntries == null || nextEntries == null) continue;

      _reconcileSource(
        source: source,
        previousEntries: prevEntries,
        updatedEntries: nextEntries,
        dismissedKeys: dismissedKeys,
        now: timestamp,
        autoAppliedByKey: autoAppliedByKey,
        uncertainByKey: uncertainByKey,
      );
    }

    return ScheduleRenameReconciliationResult(
      autoApplied: autoAppliedByKey.values.toList(),
      uncertain: uncertainByKey.values.toList(),
    );
  }

  Map<String, List<ScheduleEntry>> _groupBySource(
    List<ScheduleEntry> entries,
    String primaryId,
  ) {
    final grouped = <String, List<ScheduleEntry>>{};
    for (final entry in entries) {
      if (ScheduleMarkerEvent.isMarkerEntry(entry)) continue;
      final sourceId = entry.sourceIdentity.isEmpty
          ? primaryId
          : entry.sourceIdentity;
      grouped.putIfAbsent(sourceId, () => []).add(entry);
    }
    return grouped;
  }

  void _reconcileSource({
    required TimetableConfiguration source,
    required List<ScheduleEntry> previousEntries,
    required List<ScheduleEntry> updatedEntries,
    required Set<TimetableRenameKey> dismissedKeys,
    required DateTime now,
    required Map<TimetableRenameKey, AutoAppliedTimetableRename>
    autoAppliedByKey,
    required Map<TimetableRenameKey, PendingTimetableRename> uncertainByKey,
  }) {
    final remainingNext = List<ScheduleEntry>.from(updatedEntries);
    final remainingPrev = _matchExternalIds(
      source: source,
      previousEntries: previousEntries,
      remainingNext: remainingNext,
      dismissedKeys: dismissedKeys,
      autoAppliedByKey: autoAppliedByKey,
    );

    final prevByTitle = _groupByTitle(remainingPrev);
    final nextByTitle = _groupByTitle(remainingNext);
    final vanishedOld = [
      for (final oldTitle in source.exceptions)
        if (prevByTitle[oldTitle] case final oldList?)
          ..._unmatchedLeft(oldList, nextByTitle[oldTitle] ?? const []),
    ];
    final appearedNew = [
      for (final entry in nextByTitle.entries)
        ..._unmatchedLeft(entry.value, prevByTitle[entry.key] ?? const []),
    ];
    if (vanishedOld.isEmpty || appearedNew.isEmpty) return;

    final candidates = _buildScoredCandidates(
      source: source,
      vanishedOld: vanishedOld,
      appearedNew: appearedNew,
      dismissedKeys: dismissedKeys,
    );
    _recordMatches(
      source: source,
      candidates: candidates,
      now: now,
      autoAppliedByKey: autoAppliedByKey,
      uncertainByKey: uncertainByKey,
    );
  }

  List<ScheduleEntry> _matchExternalIds({
    required TimetableConfiguration source,
    required List<ScheduleEntry> previousEntries,
    required List<ScheduleEntry> remainingNext,
    required Set<TimetableRenameKey> dismissedKeys,
    required Map<TimetableRenameKey, AutoAppliedTimetableRename>
    autoAppliedByKey,
  }) {
    final remainingPrev = <ScheduleEntry>[];
    final pendingUidMatches = <ScheduleEntry>[];
    for (final oldEntry in previousEntries) {
      final uid = oldEntry.externalId;
      if (uid == null || uid.isEmpty) {
        remainingPrev.add(oldEntry);
        continue;
      }
      final exactIndex = remainingNext.indexWhere(
        (candidate) =>
            candidate.externalId == uid && _isExactSlot(oldEntry, candidate),
      );
      if (exactIndex != -1) {
        _recordUidRename(
          source: source,
          oldEntry: oldEntry,
          newEntry: remainingNext.removeAt(exactIndex),
          dismissedKeys: dismissedKeys,
          autoAppliedByKey: autoAppliedByKey,
        );
      } else {
        pendingUidMatches.add(oldEntry);
      }
    }
    for (final oldEntry in pendingUidMatches) {
      final matchIndex = _findBestUidMatch(oldEntry, remainingNext);
      if (matchIndex == -1) {
        remainingPrev.add(oldEntry);
        continue;
      }
      _recordUidRename(
        source: source,
        oldEntry: oldEntry,
        newEntry: remainingNext.removeAt(matchIndex),
        dismissedKeys: dismissedKeys,
        autoAppliedByKey: autoAppliedByKey,
      );
    }
    return remainingPrev;
  }

  void _recordUidRename({
    required TimetableConfiguration source,
    required ScheduleEntry oldEntry,
    required ScheduleEntry newEntry,
    required Set<TimetableRenameKey> dismissedKeys,
    required Map<TimetableRenameKey, AutoAppliedTimetableRename>
    autoAppliedByKey,
  }) {
    if (oldEntry.title == newEntry.title ||
        !source.exceptions.contains(oldEntry.title)) {
      return;
    }
    final key = (source.id, oldEntry.title, newEntry.title);
    if (dismissedKeys.contains(key)) return;
    autoAppliedByKey.putIfAbsent(
      key,
      () => AutoAppliedTimetableRename(
        sourceIdentity: source.id,
        oldTitle: oldEntry.title,
        newTitle: newEntry.title,
        included: !source.includeAll,
        newlyAdded: !source.exceptions.contains(newEntry.title),
      ),
    );
  }

  Map<String, List<ScheduleEntry>> _groupByTitle(List<ScheduleEntry> entries) {
    final grouped = <String, List<ScheduleEntry>>{};
    for (final entry in entries) {
      grouped.putIfAbsent(entry.title, () => []).add(entry);
    }
    return grouped;
  }

  List<_ScoredMatch> _buildScoredCandidates({
    required TimetableConfiguration source,
    required List<ScheduleEntry> vanishedOld,
    required List<ScheduleEntry> appearedNew,
    required Set<TimetableRenameKey> dismissedKeys,
  }) {
    final candidates = <_ScoredMatch>[];
    for (var i = 0; i < vanishedOld.length; i++) {
      for (var j = 0; j < appearedNew.length; j++) {
        final oldEntry = vanishedOld[i];
        final newEntry = appearedNew[j];
        if (oldEntry.title == newEntry.title) continue;
        final key = (source.id, oldEntry.title, newEntry.title);
        if (dismissedKeys.contains(key)) continue;
        final match = _scorePair(
          source: source,
          oldIndex: i,
          newIndex: j,
          oldEntry: oldEntry,
          newEntry: newEntry,
        );
        if (match != null) candidates.add(match);
      }
    }
    candidates.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0
          ? byScore
          : a.timeDistanceMinutes.compareTo(b.timeDistanceMinutes);
    });
    return candidates;
  }

  void _recordMatches({
    required TimetableConfiguration source,
    required List<_ScoredMatch> candidates,
    required DateTime now,
    required Map<TimetableRenameKey, AutoAppliedTimetableRename>
    autoAppliedByKey,
    required Map<TimetableRenameKey, PendingTimetableRename> uncertainByKey,
  }) {
    final usedOld = <int>{};
    final usedNew = <int>{};
    for (final match in candidates) {
      if (usedOld.contains(match.oldIndex) ||
          usedNew.contains(match.newIndex)) {
        continue;
      }
      usedOld.add(match.oldIndex);
      usedNew.add(match.newIndex);
      final key = (source.id, match.oldEntry.title, match.newEntry.title);
      if (match.isHighConfidence) {
        autoAppliedByKey.putIfAbsent(
          key,
          () => AutoAppliedTimetableRename(
            sourceIdentity: source.id,
            oldTitle: match.oldEntry.title,
            newTitle: match.newEntry.title,
            included: !source.includeAll,
            newlyAdded: !source.exceptions.contains(match.newEntry.title),
          ),
        );
        uncertainByKey.remove(key);
      } else if (!autoAppliedByKey.containsKey(key)) {
        final existing = uncertainByKey[key];
        if (existing == null ||
            match.newEntry.start.isBefore(existing.candidateStart)) {
          uncertainByKey[key] = PendingTimetableRename(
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

  int _findBestUidMatch(
    ScheduleEntry oldEntry,
    List<ScheduleEntry> candidates,
  ) {
    var bestIndex = -1;
    var bestDelta = const Duration(days: 36500);
    for (var i = 0; i < candidates.length; i++) {
      final candidate = candidates[i];
      if (candidate.externalId != oldEntry.externalId) continue;
      if (candidate.start.isAtSameMomentAs(oldEntry.start) &&
          candidate.end.isAtSameMomentAs(oldEntry.end)) {
        return i;
      }
      final delta = candidate.start.difference(oldEntry.start).abs();
      if (bestIndex == -1 || delta < bestDelta) {
        bestDelta = delta;
        bestIndex = i;
      }
    }
    return bestIndex;
  }

  List<ScheduleEntry> _unmatchedLeft(
    List<ScheduleEntry> left,
    List<ScheduleEntry> right,
  ) {
    if (right.isEmpty) return List<ScheduleEntry>.from(left);
    final remainingRight = List<ScheduleEntry>.from(right);
    final pendingLeft = <ScheduleEntry>[];
    for (final entry in left) {
      final exactIndex = remainingRight.indexWhere(
        (other) =>
            other.start.isAtSameMomentAs(entry.start) &&
            other.end.isAtSameMomentAs(entry.end),
      );
      if (exactIndex != -1) {
        remainingRight.removeAt(exactIndex);
      } else {
        pendingLeft.add(entry);
      }
    }

    final unmatched = <ScheduleEntry>[];
    for (final entry in pendingLeft) {
      if (remainingRight.isEmpty) {
        unmatched.add(entry);
        continue;
      }
      var bestIndex = 0;
      var bestDelta = entry.start.difference(remainingRight.first.start).abs();
      for (var i = 1; i < remainingRight.length; i++) {
        final delta = entry.start.difference(remainingRight[i].start).abs();
        if (delta < bestDelta) {
          bestDelta = delta;
          bestIndex = i;
        }
      }
      remainingRight.removeAt(bestIndex);
    }
    return unmatched;
  }

  _ScoredMatch? _scorePair({
    required TimetableConfiguration source,
    required int oldIndex,
    required int newIndex,
    required ScheduleEntry oldEntry,
    required ScheduleEntry newEntry,
  }) {
    if (_hasConflictingUid(oldEntry, newEntry) ||
        !_isCompatibleType(oldEntry, newEntry)) {
      return null;
    }

    final canonicalOld = CanonicalClassName.fromTitle(oldEntry.title);
    final canonicalNew = CanonicalClassName.fromTitle(newEntry.title);
    if (_hasConflictingClassCodes(canonicalOld, canonicalNew)) return null;

    final baseOld = CanonicalClassName.removeCourseCodeSuffix(canonicalOld);
    final baseNew = CanonicalClassName.removeCourseCodeSuffix(canonicalNew);
    final sameCanonical =
        baseOld.isNotEmpty && baseOld.toLowerCase() == baseNew.toLowerCase();
    final exactSlot = _isExactSlot(oldEntry, newEntry);
    final sameSlot = exactSlot || _stronglyOverlapsSameDay(oldEntry, newEntry);
    final titleSimilar = sameCanonical || _areTitlesSimilar(baseOld, baseNew);
    final canPromptUncertain =
        !source.includeAll && !source.exceptions.contains(newEntry.title);

    final (baseScore, isHighConfidence) = switch ((
      sameCanonical,
      sameSlot,
      titleSimilar,
      canPromptUncertain,
    )) {
      (true, _, _, _) => (95, true),
      (false, true, true, _) => (85, true),
      (false, true, false, true) => (60, false),
      (false, false, true, true) => (55, false),
      _ => (null, false),
    };
    if (baseScore == null) return null;

    return _ScoredMatch(
      oldIndex: oldIndex,
      newIndex: newIndex,
      oldEntry: oldEntry,
      newEntry: newEntry,
      score: baseScore + _scoreBonus(oldEntry, newEntry, exactSlot),
      isHighConfidence: isHighConfidence,
      timeDistanceMinutes: oldEntry.start
          .difference(newEntry.start)
          .abs()
          .inMinutes,
    );
  }

  bool _hasConflictingUid(ScheduleEntry oldEntry, ScheduleEntry newEntry) {
    final oldUid = oldEntry.externalId;
    final newUid = newEntry.externalId;
    return oldUid != null &&
        oldUid.isNotEmpty &&
        newUid != null &&
        newUid.isNotEmpty &&
        oldUid != newUid;
  }

  bool _isExactSlot(ScheduleEntry a, ScheduleEntry b) =>
      a.start.isAtSameMomentAs(b.start) && a.end.isAtSameMomentAs(b.end);

  bool _isCompatibleType(ScheduleEntry a, ScheduleEntry b) {
    if (a.type == b.type ||
        a.type == ScheduleEntryType.Unknown ||
        b.type == ScheduleEntryType.Unknown) {
      return true;
    }
    const lectureTypes = {ScheduleEntryType.Class, ScheduleEntryType.Online};
    return lectureTypes.contains(a.type) && lectureTypes.contains(b.type);
  }

  int _scoreBonus(ScheduleEntry oldEntry, ScheduleEntry newEntry, bool exact) =>
      (exact ? 4 : 0) +
      (oldEntry.room.isNotEmpty && oldEntry.room == newEntry.room ? 2 : 0) +
      (oldEntry.professor.isNotEmpty && oldEntry.professor == newEntry.professor
          ? 2
          : 0);

  bool _hasConflictingClassCodes(String a, String b) {
    final codesA = _suffixCodeSet(a);
    final codesB = _suffixCodeSet(b);
    return codesA.isNotEmpty &&
        codesB.isNotEmpty &&
        codesA.intersection(codesB).isEmpty;
  }

  Set<String> _suffixCodeSet(String title) {
    final suffix = CanonicalClassName.courseCodeSuffix(title);
    if (suffix == null) return const {};
    return suffix
        .split(_codeSplitPattern)
        .where((token) => token.isNotEmpty)
        .toSet();
  }

  bool _stronglyOverlapsSameDay(ScheduleEntry a, ScheduleEntry b) {
    if (!isAtSameDay(a.start, b.start)) return false;
    final overlapStart = a.start.isAfter(b.start) ? a.start : b.start;
    final overlapEnd = a.end.isBefore(b.end) ? a.end : b.end;
    final overlapMs = overlapEnd.difference(overlapStart).inMilliseconds;
    final minDurationMs = min(
      a.end.difference(a.start).inMilliseconds,
      b.end.difference(b.start).inMilliseconds,
    );
    return overlapMs > 0 && minDurationMs > 0 && overlapMs * 2 >= minDurationMs;
  }

  bool _areTitlesSimilar(String a, String b) {
    final tokensA = _contentTokens(a);
    final tokensB = _contentTokens(b);
    if (tokensA.isEmpty || tokensB.isEmpty) return false;

    final setA = tokensA.toSet();
    final setB = tokensB.toSet();
    final intersection = setA.intersection(setB).length;
    if (intersection > 0) {
      if ((2 * intersection) / (setA.length + setB.length) >= 0.5) return true;
      if (intersection == min(setA.length, setB.length)) {
        final shorter = setA.length <= setB.length
            ? tokensA.join(' ')
            : tokensB.join(' ');
        if (shorter.length >= 4) return true;
      }
    }

    final normalizedA = tokensA.join(' ');
    final normalizedB = tokensB.join(' ');
    if (normalizedA.length >= 4 && normalizedB.length >= 4) {
      final maxLen = max(normalizedA.length, normalizedB.length);
      if (1 - (_levenshtein(normalizedA, normalizedB) / maxLen) >= 0.78) {
        return true;
      }
    }
    return false;
  }

  List<String> _contentTokens(String input) => _tokenPattern
      .allMatches(input.toLowerCase())
      .map((m) => m.group(0)!)
      .where((token) => token.length >= 2 && !_genericStopWords.contains(token))
      .toList();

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
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[t.length];
  }
}

class _ScoredMatch {
  final int oldIndex;
  final int newIndex;
  final ScheduleEntry oldEntry;
  final ScheduleEntry newEntry;
  final int score;
  final bool isHighConfidence;
  final int timeDistanceMinutes;

  const _ScoredMatch({
    required this.oldIndex,
    required this.newIndex,
    required this.oldEntry,
    required this.newEntry,
    required this.score,
    required this.isHighConfidence,
    required this.timeDistanceMinutes,
  });
}
