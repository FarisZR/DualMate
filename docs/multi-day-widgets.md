# Multi-Day Home Screen Widgets

## Overview

The schedule and canteen Android home screen widgets show multiple days in a scrollable list (`ListView` backed by a `RemoteViewsService`). Each day is one row with the weekday and date on the left and the classes or meals on the right. The widget height only decides how much is visible at once; the rest is reached by scrolling.

## Behavior

- **Two-week lookahead:** Both widgets scan a rolling 14-day window (today plus 13 days) with one range query per update (`MultiDayWidgetHelper.weekDates`).
- **Today always visible:** Today is always the first row, even if there are no remaining classes or meals.
- **Skip empty future days:** Future days without entries are omitted.
- **Load failures:** If a refresh fails, the widget keeps the rows it already shows. With nothing to keep, it shows today with the "unavailable" message instead of the empty-state message.
- **Schedule shows everything:** Every class of a day is listed; the schedule widget never truncates a day or shows an overflow indicator.
- **Marker events:** Rapla marker events like `Klausurwoche`, theory-phase starts, and public holidays stay visible, render first in each day, and use their schedule-type colors (blue for special events, gray for holidays, yellow for exam markers).
- **Marker-only days:** A day with only one marker-style entry uses the full minimum day height instead of a compact chip, so the row does not leave empty vertical space.
- **State styling:** Schedule items are styled as past (grayed), current (brighter gray), or future (normal).
- **Canteen main meals plus overflow:** The canteen widget de-duplicates meals, lists only the main meals (category `main`, `Hauptgericht`, or `Wahlessen 1`/`Wahlessen 2`), and ends the row with a "+N" indicator counting the remaining meals. Tapping a row opens the app on that day.

## Layout

- Left column: localized weekday and date
- Right column: list of classes/meals
- Rows grow with their item count (variable height); there is no per-row item limit

## Performance Notes

- One range query per widget update (14-day range)
- No measuring or height budgeting: rows are plain `RemoteViews` and the launcher's list handles scrolling
- Row ids are the day's epoch day, so the list keeps stable ids across updates
