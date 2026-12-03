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
  cancelled by other refresh work is rearmed. A populated incomplete week
  stops after five automatic retries, while an empty week keeps trying at the
  longest interval. A pending initial or debounced refresh is discarded when
  its week or source changes. The refresh and any caller joining it share the
  same result and only the active request can update the visible notice.
- Automatic retries recheck visibility before the network call. The snackbar
  clears on recovery or a week or source change, and its browser link comes
  from a Rapla page that reported a problem in the requested week.
- Incomplete results never mark a window fresh or get persisted.
- Each week keeps its cached entries, latest failure and refresh time
  together. Reopening an incomplete week restores its warning and retry.
  Opening a week warms its neighbors through the view model's cache.
  The hour axis and pager share a layout profile at compact breakpoints.
- `CombinedScheduleSource` queries usable sources independently with a 45 s
  deadline when at least two can query. Results track incomplete source
  coverage alongside parser diagnostics. `ScheduleProvider` shows fresh
  entries from healthy sources and cached entries from incomplete ones.
  A bounded in-memory cache retains each source's last complete result
  through rotating outages, including a complete empty result. An overlapping
  successful refresh replaces only the part it covers, including overnight
  events that cross into an adjacent window. When memory covers every failed
  source, the fallback skips the database read.
- Rapla can infer dates for a yearless response if all headers match the
  requested week. HTTP failures leave coverage incomplete without producing
  parser reports.
- An unusable additional timetable contributes incomplete coverage, so its
  cached classes are kept and healthy timetables are still visible. An
  unusable main timetable shows the "link can't be opened" banner.
- Saving an additional timetable with an empty allowlist prompts even when
  the class preview is empty.

## Tests

- `test/schedule/ui/weeklyschedule/weekly_schedule_rapid_navigation_test.dart`
- `test/schedule/ui/viewmodels/weekly_schedule_reconnect_retry_test.dart`
- `test/schedule/ui/weeklyschedule/weekly_schedule_load_failure_test.dart`
- `test/schedule/service/combined_schedule_source_test.dart`
- `test/schedule/business/schedule_provider_incomplete_merge_test.dart`
