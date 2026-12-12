---
title: Align navigation, settings, canteen and Dualis with Material 3 on Android
date: 2026-12-11
type: ui-fix
---

# Problem

The older pages mixed custom drawer rows, fixed-width tables and legacy theme
overrides with newer Material controls. The four main sections were hidden
behind a drawer, while Dualis used a bottom bar for its two views. The canteen
page could lose a visible menu after a failed refresh, keep cached meals
hidden behind a slow request, and animate old and new rows together. On narrow phones the Dualis summary
could overflow at larger font sizes. New semester choices could also stay
hidden until the selection changed.

# Solution

- Generate light and dark color roles from the system accent on Android 12
  and newer (`com.fariszr.dualmate/theme` channel), falling back to DualMate
  red on older versions. Use harmonized Material 3 surface containers, theme
  `outlineVariant` dividers, native `AppBar` scroll-under fills, and the
  modern progress indicator theme while keeping timetable event colors fixed
  for contrast.
- Replace the drawer with a bottom navigation bar on phones and a navigation
  rail from 600dp (with filled selected icons). Back from another section
  returns to Schedule. Settings opens its own route and leaves the active
  destination selected.
- Schedule and Canteen own a single contextual `AppBar` (forwarding shared
  actions via `MainBarScope`) to avoid stacked duplicate headers.
- Redesign the weekly schedule on an edge-to-edge `surfaceContainerLow` canvas
  with `8dp`-rounded `surfaceContainerLowest` hour cells separated by `2dp`
  gaps, aligned flush with event blocks, centered day headers with a circular
  `primary` badge for today, a `primary` current-time indicator, and no
  past-time overlay or `< >` week arrows.
- Switch Dualis Overview and Exams with an M3 Expressive connected button
  group (`pager_view_switcher`). Use tonal buttons with 48dp touch targets
  and keep horizontal `TabBarView` swiping.
- Group related settings in connected rows. Keep the color mode sheet open
  during a save and offer a retry in place if it fails. About keeps the
  version, privacy policy and licenses together in a scrollable sheet.
- Replace Canteen's stacked headers and prev/next buttons with a location/month
  `AppBar`, a horizontally scrollable day strip synced with the `PageView`,
  and three toggleable single-select `FilterChip`s (`No pork`, `Vegetarian`,
  `Vegan`, no redundant `All` chip). Keep grouped `MealCard`s scannable with
  leading dietary emojis and move allergen chips into the detail sheet.
- Keep the current canteen menu visible while it refreshes or after a refresh
  fails, use one transition for the first load, and keep the selected day
  visible when an earlier week changes its index. Scale day chips with text
  size. Share one header between meal cards and details so the price can
  move below the title when space is tight.
- Show onboarding steps in a scrolling area above a fixed action bar. Keep
  a single list of visited steps for Back and saving. Block navigation while
  Finish saves the selected branch.
- Dates shares the Schedule detail sheet's Hide and Undo actions. Carry
  `sourceIdentity` on `ImportantEvent` and use the page context so a failed
  Undo can still show feedback after the original row disappears.
- Keep reminder notices below the status bar. Expose one localized loading
  status to screen readers across startup, Dualis, Dates and customization.
- Modernize legacy dialogs (`ExactAlarmPermissionDialog`, `RateInStoreDialog`,
  `WidgetHelpDialog`, `HelpDialog`) with M3 `AlertDialog` icons and filled /
  tonal actions.
- Stack the two GPA values when space is limited. Show credit progress only
  when the total is known. Build result rows lazily and use the exam grade
  state for pending, passed and failed labels. Listen for both the selected
  semester and the view model's `semesterNames` notification.

# Verification

Run `flutter test` for English and German layout, selection, refresh, loading,
hide/undo, and navigation coverage. Run `scripts/run_cold_navigation_perf_suite.sh`
on Android to exercise cold launches, section navigation and long lists. The
harness targets the canteen page view (`canteen_page_view`) and Dualis switcher
(`pager_view_switcher`) by key.

For the separate combined journey, set `PERF_TARGETS=combined`. The Dualis
grades list sits inside a horizontal pager, so check the vertical scroll
position for the list fling and wait for the exam page to finish sliding
into place after tapping its button. The combined report includes the failed
steps if a gesture misses its target.
