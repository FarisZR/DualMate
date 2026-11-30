---
title: Commit offline database snapshots as a unit
category: architecture
date: 2026-11-29
features: [timetable, canteen, dates, class-reminders, android-widgets]
---

A refresh can overlap navigation, a source change, background work, or an
Android widget read. Separate delete and insert calls exposed empty or partly
updated data. Canteen preferences could also describe a different location from
the cached rows. Use repository operations that commit all data belonging to
the same snapshot.

- Timetable refresh checks the persisted configuration revision, captures the
  previous entries and coverage, and replaces entries and coverage in one
  transaction. Reads and replacement use the same half-open overlap rule.
  An incomplete parse retains the last committed data. Previews commit with
  timetable configuration and keep existing query coverage semantics.
- Timetable visibility changes reload the currently open week from SQLite.
  This keeps Hide and Undo usable with data already on the device during a
  service outage.
- Database version 8 adds canteen selection and revision. On first access it
  imports the older preferences and retains meals when their location matches.
  Selecting another canteen clears meals in the same transaction. An earlier
  in-flight response cannot write against a newer revision.
- Dates fetches a complete feed for a database and year, replaces it
  transactionally, and applies one past/future filter to cached and fresh
  entries. Version 9 stores each entry's end time and room, so offline entries
  match fresh ones.
  Reminder rules and notification-manifest rows also clear together.
- The two Android widget readers share the same read-only database opener. A
  query failure lets a widget retain its previous display. Schedule times
  retain their instant until rendering or alarm scheduling, including the
  repeated local hour when daylight saving ends.

- The SQLite timetable configuration is the only one. Onboarding, the source
  dialogs, debug overrides and the grades logout all go through
  `ScheduleSourceProvider`. Preferences are read only to migrate a pre-v7
  install.
- Installing v2 over this version lowers the database version to 7 but keeps
  the newer table and columns. Migrations therefore skip columns that already
  exist, and version 8 recreates `CanteenCacheState`, so a repeated upgrade
  reads the canteen choice from the preferences v2 kept up to date.
- A refresh replaces the cache only when the source read the whole requested
  range. A Rapla month page covers only its own month, so the following
  month's page is part of the request when the requested week reaches into it.
  An iCal download must end with `END:VCALENDAR` and close every event.

Regression coverage uses the production database opening and migration path
with SQLite FFI, plus Flutter widget tests for timetable visibility and
Android unit tests for alarm scheduling.

[Decision log](../../plans/2026-11-29-untangle-persistence.md)
