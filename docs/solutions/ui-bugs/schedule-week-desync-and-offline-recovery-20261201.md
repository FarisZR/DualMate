---
title: Schedule week desync, offline recovery and partial timetable outages
date: 2026-12-01
category: ui-bugs
---

## Problem

The 2026-12-01 Android dogfood audit (`docs/audits/2026-12-01-android-dogfood.md`)
found that the weekly schedule could show one week in the grid and another in
the header, stay blank after the connection came back, and hide a healthy main
timetable when an additional timetable failed.

- **Week desync.** `WeeklyScheduleViewModel.initialize()` runs at idle priority
  after the Schedule section appears. It reset `currentDateStart` to today even
  when the student had already paged ahead, so header, Current week button and
  pull-to-refresh moved back to today while the pager stayed in the future.
- **Blank week after reconnect.** A failed fetch for an uncached week set
  `updateFailed`, which auto-cleared after 5 seconds. Nothing retried the week.
- **Partial outage.** `CombinedScheduleSource` used `Future.wait`, so one
  additional source dropping its socket failed the whole query.

## Solution

- The view model commits the student's week synchronously
  (`_commitVisibleWeek`). After the first user navigation, deferred startup
  work and late results for other weeks can no longer move the visible state
  (`_hasUserSelectedWeek`, guard in `_applyVisibleSchedule`). The page also
  jumps the pager to the model's week if they ever disagree after settling.
- An empty week that fails (or returns an incomplete result) shows a
  persistent "Couldn't load this week" notice with Retry. The visible week is
  retried with backoff (2, 4, 8, 15, 30 s) while the app is in the foreground
  and the Schedule section is visible, immediately on resume, and a retry
  cancelled by other refresh work is rearmed. Incomplete weeks stop after five
  automatic retries.
- Incomplete results never mark a window fresh or get persisted.
- `CombinedScheduleSource` queries every source independently, attributes
  failures with `ParseError.forSource`, and times out a stalled source after
  45 s when several timetables are configured. `ScheduleProvider
  .mergeIncompleteSchedule` shows fresh entries from healthy sources and the
  cached entries of failed ones.
- An unusable additional timetable is left out instead of disabling the whole
  schedule; only an unusable main timetable shows the "link can't be opened"
  banner.

## Tests

- `test/schedule/ui/weeklyschedule/weekly_schedule_rapid_navigation_test.dart`
- `test/schedule/ui/viewmodels/weekly_schedule_reconnect_retry_test.dart`
- `test/schedule/ui/weeklyschedule/weekly_schedule_load_failure_test.dart`
- `test/schedule/service/combined_schedule_source_test.dart`
- `test/schedule/business/schedule_provider_incomplete_merge_test.dart`
