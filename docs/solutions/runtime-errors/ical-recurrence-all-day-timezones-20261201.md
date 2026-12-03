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
- HTTP feeds unfold before UTF-8 decoding. Exclusions apply to the recurrence
  set before the output limit. Missing or duplicate series IDs and unusable
  embedded time zones leave coverage incomplete while readable classes remain.
- Date-only events become one 08:00–18:00 entry per day, matching how Rapla
  shows holidays, so the time grid stays readable.
- An unreadable recurrence makes the import incomplete when it may overlap
  the requested window. A validated end date can establish that an unsupported
  series cannot extend into that window. The diagnostic remains reportable.
- Calendar timestamps and rule values are validated before expansion.
  Repeated wall times use the first occurrence, including when matching an
  exclusion. Parser diagnostics use fixed messages so event titles and raw
  calendar properties stay out of error reporting.
- `IcalScheduleSource.isValidUrl` requires an `http`, `https`, `webcal` or
  `webcals` scheme and a host. Onboarding and the timetable editor share the
  same validation as the HTTP request, which reads both webcal schemes via
  HTTPS.

## Tests

- `test/schedule/service/ical/ical_parser_recurrence_test.dart` (includes the
  audit feed as `file_resources/qa_audit.ics` and the RFC 5545 `WKST` example)
- `test/schedule/service/ical/ical_url_validation_test.dart`
