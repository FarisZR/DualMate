---
title: Preserve timetable recovery and source-specific data after the dogfood audit
category: runtime-errors
date: 2026-12-02
features: [schedule, ical, dualis, canteen, android]
---

# Dogfood review follow-up

- Schedule refreshes retain the latest verified result for each responding
  source in a bounded in-memory cache, including a verified empty timetable.
  A complete overlapping refresh updates the part it covers. Incomplete
  windows leave persisted coverage and change notifications alone.
- The weekly view keeps its cached entries, latest failure and successful
  refresh time together. Returning to an incomplete week restores its warning
  and retry, and returning during a fetch can still show the new entries.
  The hour axis and pager share one layout profile, including seven-day weeks
  at widths near the compact breakpoint.
- The iCalendar parser validates dates, event spans and recurrence selectors
  before using them to establish coverage. An unsupported series that ends
  before the requested window can still produce a diagnostic. Parser
  diagnostics omit titles and raw feed properties.
- Dualis keeps a usable local session through a failed renewal and shares a
  pending renewal across concurrent requests. A cancelled request stops
  waiting without cancelling the other requests. Logout clears local
  authentication even when the server refuses to revoke the session.
- The Stuttgart Central feed decodes its own allergen and additive codes.
  Older cached codes and codes from sources without a verified legend display
  verbatim. An additional timetable with an empty allowlist prompts before
  saving even when the class preview is empty.

The Android background database retry, SharedPreferences dependency upgrade
and Sentry QA environment each have separate verification requirements. See
[background failure handling](sentry-schedule-and-background-failures-20261202.md)
for their individual behavior and motivation.
