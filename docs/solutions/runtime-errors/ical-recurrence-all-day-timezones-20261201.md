---
title: iCal parser drops recurring, all-day and zoned events
date: 2026-12-01
category: runtime-errors
---

## Problem

`IcalParser` matched `DTSTART`/`DTEND` with a single date-time regex. Recurring
events only produced their first occurrence, `VALUE=DATE` all-day events were
dropped, UTC (`Z`) and `TZID` times were read as device-local wall time, and
folded or escaped text was left raw. A feed could import "successfully" while
missing classes. Any string was also accepted as an iCal URL, so a typo such as
`not-a-calendar` reached the network and surfaced as "No connection!".

## Solution

- Rewrote `lib/schedule/service/ical/ical_parser.dart` (RFC 5545):
  line unfolding, text unescaping, `DURATION`, `STATUS:CANCELLED`, UTC and
  `TZID` (timezone package, 10-year database initialized lazily inside the
  parser isolate, common Windows zone names mapped), and `RRULE` expansion for
  `DAILY/WEEKLY/MONTHLY/YEARLY` with `INTERVAL`, `COUNT`, `UNTIL`, `BYDAY`
  (monthly ordinals), `BYMONTHDAY`, `BYMONTH`, `BYSETPOS` and `WKST`, plus
  `RDATE`, `EXDATE` and `RECURRENCE-ID` overrides. Expansion is bounded by the
  query range. Recurrences are computed on the wall clock of the event's zone,
  so weekly classes keep their local time across DST.
- The content reader recognizes the calendar, event and time-zone components
  in the same unfolded feed. A malformed component or unreadable time leaves
  the result incomplete, while readable classes can still be displayed.
  Nominal day durations allow for UTC-offset changes when searching for
  events that overlap the requested window.
- Date-only events become one 08:00–18:00 entry per day, matching how Rapla
  shows holidays, so the time grid stays readable.
- A recurrence rule the parser cannot interpret is reported as
  `ParseError.missingRange`: the import is incomplete and cannot replace cached
  classes.
- `IcalScheduleSource.isValidUrl` requires an `http`, `https`, `webcal` or
  `webcals` scheme and a host. Onboarding and the timetable editor share the
  same validation as the HTTP request, which reads both webcal schemes via
  HTTPS.

## Tests

- `test/schedule/service/ical/ical_parser_recurrence_test.dart` (includes the
  audit feed as `file_resources/qa_audit.ics` and the RFC 5545 `WKST` example)
- `test/schedule/service/ical/ical_url_validation_test.dart`
