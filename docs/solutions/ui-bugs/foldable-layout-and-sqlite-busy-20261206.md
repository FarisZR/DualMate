---
title: Fix Foldable Layout Stuck After Folding and SQLite Busy Contention
date: 2026-12-06
category: ui-bugs
tags: [foldable, responsive-layout, mediaquery, sqlite, sentry]
---

# Fix Foldable Layout Stuck After Folding and SQLite Busy Contention

## Problem
1. **DUALMATE-27 / DUALMATE-28 (`FlutterError: A RenderFlex overflowed by 6.0 pixels on the bottom.`)**:
   - `MainPage.build` called `PlatformUtil.isTablet()`, which read `MediaQueryData.fromView(_implicitView())` without subscribing to `MediaQuery`.
   - After unfolding a foldable into tablet layout (permanent `250dp` sidebar) and folding back to the narrow cover screen (`443dp`), `MainPage` never rebuilt, leaving the `250dp` sidebar crushing the 5-day timetable into `~192dp` and overflowing the weekday header (`MON`/`TUE`/`WED`/`THU`/`FRI`) by `6.0px`.
2. **DUALMATE-26 / DUALMATE-1Q / DUALMATE-20 (`SqfliteDatabaseException: database is locked (code 5 SQLITE_BUSY)`)**:
   - `DatabaseAccess.open` did not set `PRAGMA busy_timeout`, so concurrent SQLite access between the foreground isolate, WorkManager background isolate, and Android home-screen widget threw `SQLITE_BUSY` immediately on `BEGIN IMMEDIATE` or `PRAGMA journal_mode`.

## Solution
- Updated `PlatformUtil.isPhone([BuildContext? context])` and `PlatformUtil.isTablet([BuildContext? context])` to read `MediaQuery.sizeOf(context)` when a `BuildContext` is provided, and passed `context` from `MainPage` (resetting `_isDrawerOpen` when entering tablet mode) and `OnboardingPageBackground`.
- Added `maxLines: 1, softWrap: false, overflow: TextOverflow.clip` to the weekday header `Text` in `ScheduleWidget` so narrow windows cannot wrap and overflow.
- Configured `PRAGMA busy_timeout = 5000` in `DatabaseAccess.open`'s `onConfigure` and added a concise `_retryIfBusy` helper for transient `SQLITE_BUSY` / `database is locked` errors on database open and queries/transactions.
