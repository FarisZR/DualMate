---
module: Schedule
date: 2026-12-05
problem_type: ui_bug
component: timetable_customization
root_cause: exact_title_whitelist_drops_renamed_events
resolution_type: architecture
severity: high
tags: [schedule, whitelist, renames, material3, reminders, foldables]
---

# Preserving renamed events across multi-class timetables

Additional timetables run in whitelist mode (`includeAll = false`) and match
events by exact title in `TimetableModuleSelections`. When Rapla or iCal edits
an event title (such as removing a trailing class code like `KA-TINF25B6` or
fixing a typo), the event silently vanished from the schedule, widget, and
reminders and appeared as removed in diffs.

`TimetableRepository.persistSchedule` now reconciles unfiltered previous and
updated entries per source via `ScheduleRenameReconciler` in the same SQLite
transaction (schema v10 adds `ScheduleEntries.externalId` for iCal `UID` and
`PendingTimetableRenames`). High-confidence matches (known UID, matching base
title after trailing DHBW class-code removal without conflicting codes, or
overlapping same-day slot with similar wording) auto-follow
`TimetableModuleSelections`, migrate matching `ClassReminderRules`, connect as
updates in `ScheduleDiffCalculator`, and show a floating Material 3 `SnackBar`
with `Undo`. Uncertain whitelist matches persist until resolved in a Material 3
standard bottom sheet (`TimetableRenameReviewSheet`) that caps at `640dp` on
tablets, avoids vertical foldable hinges via `MediaQuery.displayFeaturesOf`,
and protects pending one-time reminder rules from premature deletion.
