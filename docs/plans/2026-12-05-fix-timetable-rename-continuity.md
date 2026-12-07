---
title: Preserve renamed events in timetable selections
date: 2026-12-05
type: fix
---

# Preserve renamed events in timetable selections

Additional timetables default to whitelist mode (`includeAll = false`), storing
selected modules by exact title in `TimetableModuleSelections`. When a DHBW
planner renames an event in Rapla or iCal (for example stripping a trailing
class code from `Klausur Netztechnik  KA-TINF25B6` to `Klausur Netztechnik`),
the renamed event stops matching and silently disappears from the timetable,
widget, and reminders while background diffing treats it as removed.

## Solution

1. **Backwards-compatible class-code suffix matching & iCal UIDs**
   - Keep `CanonicalClassName.fromTitle` and `SchedulePrettifier` unchanged so
     existing reminder rules and independently toggleable group courses never
     break or merge.
   - Add `CanonicalClassName.courseCodeSuffix` / `removeCourseCodeSuffix` for
     trailing DHBW class codes (`KA-TINF25B6`, multi-class lists) and parse
     iCal `UID` into `ScheduleEntry.externalId` (SQLite schema v10).

2. **Sync-time rename reconciliation (`ScheduleRenameReconciler`)**
   - Reconcile unfiltered `previous` vs `updated` entries per source inside
     `TimetableRepository.persistSchedule` across all event types (classes,
     online sessions, exams, special events).
   - Match known non-empty `externalId`s before title heuristics and reject
     conflicting non-empty `externalId`s or conflicting trailing class codes.
   - **High-confidence matches** (known UID, identical base title after
     removing trailing class codes, or same time slot with strong title
     similarity): auto-follow `TimetableModuleSelections`, migrate matching
     `ClassReminderRules`, connect `oldTitle -> newTitle` in
     `ScheduleDiffCalculator` (including unequal-count groups), and show a
     Material 3 floating `SnackBar` with **Undo**.
   - **Uncertain matches** (whitelist sources only): persist candidates in
     `PendingTimetableRenames`, protect one-time reminder rules while pending,
     and present them in a Material 3 **Standard (non-modal) Bottom Sheet**
     docked above the navigation bar (`28dp` top corners, accessible drag
     handle, `SafeArea`, no scrim, `maxWidth: 640dp` centered on tablets and
     hinge-aware on foldables).

3. **Customize Timetable clarity**
   - Display a subtle *"Not in current schedule"* / *"Nicht im aktuellen Plan"*
     subtitle on orphaned selections with no active entries in that source.
