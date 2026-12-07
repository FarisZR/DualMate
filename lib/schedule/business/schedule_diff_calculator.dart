import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';

class ScheduleDiffCalculator {
  ScheduleDiff calculateDiff(
    Schedule oldSchedule,
    Schedule newSchedule, {
    Map<String, String> renamedTitles = const {},
  }) {
    var oldEntries = List<ScheduleEntry>.from(oldSchedule.entries);
    var newEntries = List<ScheduleEntry>.from(newSchedule.entries);

    var removedEntries = <ScheduleEntry>[];
    var addedEntries = <ScheduleEntry>[];

    for (var entry in oldEntries) {
      if (!newEntries.any(
        (ScheduleEntry element) => _areScheduleEntriesEqual(element, entry),
      )) {
        removedEntries.add(entry);
      }
    }

    for (var entry in newEntries) {
      if (!oldEntries.any(
        (ScheduleEntry element) => _areScheduleEntriesEqual(element, entry),
      )) {
        addedEntries.add(entry);
      }
    }

    var scheduleDiff = _tryConnectNewAndOldEntries(
      addedEntries,
      removedEntries,
      renamedTitles: renamedTitles,
    );

    return scheduleDiff;
  }

  bool _areScheduleEntriesEqual(ScheduleEntry entry1, ScheduleEntry entry2) {
    return entry1.sourceIdentity == entry2.sourceIdentity &&
        entry1.start.isAtSameMomentAs(entry2.start) &&
        entry1.end.isAtSameMomentAs(entry2.end) &&
        entry1.type == entry2.type &&
        entry1.room == entry2.room &&
        entry1.details == entry2.details &&
        entry1.title == entry2.title &&
        entry1.professor == entry2.professor;
  }

  ScheduleDiff _tryConnectNewAndOldEntries(
    List<ScheduleEntry> addedEntries,
    List<ScheduleEntry> removedEntries, {
    Map<String, String> renamedTitles = const {},
  }) {
    var allDistinctTitles = <String>[];

    String oldKey(ScheduleEntry e) {
      final raw = '${e.sourceIdentity}|${e.title}';
      final mapped = renamedTitles[raw];
      return mapped != null ? '${e.sourceIdentity}|$mapped' : raw;
    }

    String newKey(ScheduleEntry e) => '${e.sourceIdentity}|${e.title}';

    allDistinctTitles.addAll(addedEntries.map(newKey));
    allDistinctTitles.addAll(removedEntries.map(oldKey));
    allDistinctTitles = allDistinctTitles.toSet().toList();

    var updatedEntries = <UpdatedEntry>[];
    var newEntries = <ScheduleEntry>[];
    var oldEntries = <ScheduleEntry>[];

    for (var intersectingTitle in allDistinctTitles) {
      var oldElementsWithName = removedEntries
          .where((ScheduleEntry e) => oldKey(e) == intersectingTitle)
          .toList();

      var newElementsWithName = addedEntries
          .where((ScheduleEntry e) => newKey(e) == intersectingTitle)
          .toList();

      removedEntries.removeWhere(
        (ScheduleEntry e) => oldKey(e) == intersectingTitle,
      );
      addedEntries.removeWhere(
        (ScheduleEntry e) => newKey(e) == intersectingTitle,
      );

      if (newElementsWithName.isEmpty && oldElementsWithName.isNotEmpty) {
        oldEntries.addAll(oldElementsWithName);
        continue;
      }

      if (oldElementsWithName.isEmpty && newElementsWithName.isNotEmpty) {
        newEntries.addAll(newElementsWithName);
        continue;
      }

      if (oldElementsWithName.length == 1 && newElementsWithName.length == 1) {
        updatedEntries.add(
          UpdatedEntry(
            newElementsWithName[0],
            newElementsWithName[0].getDifferentProperties(
              oldElementsWithName[0],
            ),
          ),
        );
        continue;
      }

      if (oldElementsWithName.isNotEmpty && newElementsWithName.isNotEmpty) {
        final hasRenamed = oldElementsWithName.any(
          (e) => renamedTitles.containsKey('${e.sourceIdentity}|${e.title}'),
        );
        _matchMNChangedElements(
          oldElementsWithName,
          newElementsWithName,
          updatedEntries,
          oldEntries,
          newEntries,
          pairPartialMatches: hasRenamed,
        );
        continue;
      }
    }

    return ScheduleDiff(
      updatedEntries: updatedEntries,
      removedEntries: oldEntries,
      addedEntries: newEntries,
    );
  }

  void _matchMNChangedElements(
    List<ScheduleEntry> oldElementsWithName,
    List<ScheduleEntry> newElementsWithName,
    List<UpdatedEntry> updatedEntries,
    List<ScheduleEntry> oldEntries,
    List<ScheduleEntry> newEntries, {
    bool pairPartialMatches = false,
  }) {
    if (oldElementsWithName.length == newElementsWithName.length ||
        pairPartialMatches) {
      final remainingOld = List<ScheduleEntry>.from(oldElementsWithName);
      final remainingNew = List<ScheduleEntry>.from(newElementsWithName);
      while (remainingOld.isNotEmpty && remainingNew.isNotEmpty) {
        var bestOld = 0;
        var bestNew = 0;
        var bestDelta = remainingOld[0].start
            .difference(remainingNew[0].start)
            .abs();
        for (var i = 0; i < remainingOld.length; i++) {
          for (var j = 0; j < remainingNew.length; j++) {
            final delta = remainingOld[i].start
                .difference(remainingNew[j].start)
                .abs();
            if (delta < bestDelta) {
              bestDelta = delta;
              bestOld = i;
              bestNew = j;
            }
          }
        }
        final oldElement = remainingOld.removeAt(bestOld);
        final nearestElement = remainingNew.removeAt(bestNew);
        updatedEntries.add(
          UpdatedEntry(
            nearestElement,
            nearestElement.getDifferentProperties(oldElement),
          ),
        );
      }
      oldEntries.addAll(remainingOld);
      newEntries.addAll(remainingNew);
    } else {
      oldEntries.addAll(oldElementsWithName);
      newEntries.addAll(newElementsWithName);
    }
  }
}

class ScheduleDiff {
  final List<ScheduleEntry> addedEntries;
  final List<ScheduleEntry> removedEntries;
  final List<UpdatedEntry> updatedEntries;

  ScheduleDiff({
    List<ScheduleEntry>? addedEntries,
    List<ScheduleEntry>? removedEntries,
    List<UpdatedEntry>? updatedEntries,
  }) : addedEntries = addedEntries ?? [],
       removedEntries = removedEntries ?? [],
       updatedEntries = updatedEntries ?? [];

  bool didSomethingChange() {
    return addedEntries.isNotEmpty ||
        removedEntries.isNotEmpty ||
        updatedEntries.isNotEmpty;
  }
}

class UpdatedEntry {
  final ScheduleEntry entry;
  final List<String> properties;

  UpdatedEntry(this.entry, this.properties);
}
